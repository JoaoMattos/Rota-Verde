/**
 * Preenche coordenadas de registros criados antes da geocodificação existir.
 *
 * Trata dois casos:
 *
 * 1. usuários sem latitude/longitude;
 * 2. coletas paradas no ponto fixo que o cliente antigo enviava
 *    (-19.9167, -43.9345), que colocava toda oferta no mesmo lugar do mapa.
 *
 * Uso:
 *   npx ts-node prisma/geocode-backfill.ts            # aplica
 *   npx ts-node prisma/geocode-backfill.ts --dry-run  # apenas relata
 *
 * Respeita o intervalo entre chamadas exigido pelo Nominatim, então a execução
 * leva cerca de um segundo por registro.
 */
import { PrismaClient } from '@prisma/client';
import { GeocodingService } from '../src/geocoding/geocoding.service';

const prisma = new PrismaClient();
const geocoding = new GeocodingService();

/** Ponto que o frontend antigo usava quando o perfil não tinha coordenadas. */
const PONTO_FIXO_ANTIGO = { lat: -19.9167, lng: -43.9345 };
const TOLERANCIA = 0.0001;

const ehPontoFixoAntigo = (lat: number, lng: number) =>
  Math.abs(lat - PONTO_FIXO_ANTIGO.lat) < TOLERANCIA &&
  Math.abs(lng - PONTO_FIXO_ANTIGO.lng) < TOLERANCIA;

async function main() {
  const dryRun = process.argv.includes('--dry-run');
  if (dryRun) console.log('Modo simulação: nada será gravado.\n');

  let usuariosOk = 0;
  let usuariosFalha = 0;
  let coletasOk = 0;
  let coletasFalha = 0;

  const usuarios = await prisma.usuario.findMany({
    where: { OR: [{ latitude: null }, { longitude: null }] },
    select: { id: true, endereco: true, numero: true, cep: true, cidade: true, estado: true },
  });

  console.log(`Usuários sem coordenadas: ${usuarios.length}`);

  for (const u of usuarios) {
    const c = await geocoding.geocodificar(u);
    if (!c) {
      usuariosFalha++;
      console.log(`  usuário ${u.id}: não resolvido`);
      continue;
    }
    if (!dryRun) {
      await prisma.usuario.update({
        where: { id: u.id },
        data: { latitude: c.latitude, longitude: c.longitude },
      });
    }
    usuariosOk++;
    console.log(`  usuário ${u.id}: ${c.latitude}, ${c.longitude}`);
  }

  const coletas = await prisma.coleta.findMany({
    select: { id: true, enderecoOrigem: true, latOrigem: true, lngOrigem: true, geradorId: true },
  });

  const suspeitas = coletas.filter((c) => ehPontoFixoAntigo(c.latOrigem, c.lngOrigem));
  console.log(`\nColetas no ponto fixo antigo: ${suspeitas.length}`);

  for (const col of suspeitas) {
    let c = await geocoding.geocodificar({ endereco: col.enderecoOrigem });

    if (!c) {
      const g = await prisma.usuario.findUnique({
        where: { id: col.geradorId },
        select: { latitude: true, longitude: true },
      });
      if (g?.latitude != null && g?.longitude != null) {
        c = { latitude: g.latitude, longitude: g.longitude };
      }
    }

    if (!c) {
      coletasFalha++;
      console.log(`  coleta ${col.id}: não resolvida`);
      continue;
    }

    if (!dryRun) {
      await prisma.coleta.update({
        where: { id: col.id },
        data: { latOrigem: c.latitude, lngOrigem: c.longitude },
      });
    }
    coletasOk++;
    console.log(`  coleta ${col.id}: ${c.latitude}, ${c.longitude}`);
  }

  console.log(
    `\nResumo — usuários: ${usuariosOk} atualizados, ${usuariosFalha} sem resultado. ` +
      `Coletas: ${coletasOk} atualizadas, ${coletasFalha} sem resultado.`,
  );
  if (usuariosFalha + coletasFalha > 0) {
    console.log('Registros sem resultado precisam de revisão manual do endereço.');
  }
}

main()
  .catch((e) => {
    console.error(e);
    process.exitCode = 1;
  })
  .finally(() => prisma.$disconnect());
