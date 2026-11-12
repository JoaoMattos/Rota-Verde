/**
 * Recalcula coordenadas de registros gravados antes de a geocodificação
 * funcionar de verdade.
 *
 * Trata três casos:
 *
 * 1. usuários sem latitude/longitude;
 * 2. coletas paradas em algum dos pontos plantados — coordenadas que nunca
 *    descreveram o endereço real e sim uma falha de origem;
 * 3. coletas sem coordenada alguma.
 *
 * Uso:
 *   npm run geocode:backfill -- --dry-run   # apenas relata
 *   npm run geocode:backfill                # aplica
 *
 * A execução é lenta de propósito: o serviço de geocodificação serializa as
 * chamadas para respeitar o limite dos provedores.
 */
import { PrismaClient } from '@prisma/client';
import { GeocodingService } from '../src/geocoding/geocoding.service';

const prisma = new PrismaClient();
const geocoding = new GeocodingService();

/**
 * Coordenadas que aparecem no banco sem nunca terem descrito um endereço.
 *
 * A primeira é o ponto fixo que o cliente antigo enviava quando o perfil não
 * tinha coordenadas. A segunda é o centroide de Belo Horizonte devolvido pela
 * BrasilAPI, que responde o mesmo par para qualquer CEP do município — medido
 * em 12/09/2026 contra seis bairros distintos.
 *
 * Ambas empilham toda oferta num único ponto do mapa, que é a assinatura do
 * problema e o critério para reprocessar o registro.
 */
const PONTOS_PLANTADOS = [
  { lat: -19.9167, lng: -43.9345, origem: 'ponto fixo do cliente antigo' },
  { lat: -19.92083, lng: -43.93778, origem: 'centroide da BrasilAPI' },
];

const TOLERANCIA = 0.0005;

function pontoPlantado(lat: number | null, lng: number | null) {
  if (lat == null || lng == null) return null;
  return (
    PONTOS_PLANTADOS.find(
      (p) =>
        Math.abs(lat - p.lat) < TOLERANCIA && Math.abs(lng - p.lng) < TOLERANCIA,
    ) ?? null
  );
}

/**
 * Descobre o CEP a partir do endereço gravado na coleta.
 *
 * A coleta não guarda CEP — não é coluna da tabela —, e o texto do endereço
 * sozinho não resolve, porque o Nominatim não indexa logradouro brasileiro.
 * O ViaCEP aceita busca por estado, cidade e logradouro, e devolve o CEP, que
 * é o que a geocodificação precisa.
 *
 * Espera o formato que a tela produz: "Logradouro, Bairro, Cidade - UF, número".
 */
async function cepDoEndereco(endereco: string | null): Promise<string | null> {
  if (!endereco) return null;

  const m = endereco.match(/^(.*?),.*?,\s*([^,]+?)\s*-\s*([A-Za-z]{2})\b/);
  if (!m) return null;

  const [, logradouro, cidade, uf] = m;
  if (logradouro.trim().length < 3) return null;

  const url =
    `https://viacep.com.br/ws/${encodeURIComponent(uf.trim())}` +
    `/${encodeURIComponent(cidade.trim())}` +
    `/${encodeURIComponent(logradouro.trim())}/json/`;

  try {
    const resposta = await fetch(url, {
      headers: { Accept: 'application/json' },
    });
    if (!resposta.ok) return null;
    const dados = (await resposta.json()) as Array<{ cep?: string }>;
    return Array.isArray(dados) && dados[0]?.cep ? dados[0].cep : null;
  } catch {
    return null;
  }
}

async function main() {
  const dryRun = process.argv.includes('--dry-run');
  if (dryRun) console.log('Modo simulação: nada será gravado.\n');

  let usuariosOk = 0;
  let usuariosFalha = 0;
  let coletasOk = 0;
  let coletasFalha = 0;

  // ---------------------------------------------------------- usuários
  const usuarios = await prisma.usuario.findMany({
    where: { OR: [{ latitude: null }, { longitude: null }] },
    select: {
      id: true,
      endereco: true,
      numero: true,
      cep: true,
      cidade: true,
      estado: true,
    },
  });

  console.log(`Usuários sem coordenadas: ${usuarios.length}`);

  for (const u of usuarios) {
    const c = await geocoding.geocodificar(u);
    if (!c) {
      usuariosFalha++;
      console.log(`  usuário ${u.id}: não resolvido (cep ${u.cep ?? 'ausente'})`);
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

  // ---------------------------------------------------------- coletas
  const coletas = await prisma.coleta.findMany({
    select: {
      id: true,
      enderecoOrigem: true,
      latOrigem: true,
      lngOrigem: true,
      geradorId: true,
    },
  });

  const suspeitas = coletas
    .map((c) => ({ coleta: c, motivo: pontoPlantado(c.latOrigem, c.lngOrigem) }))
    .filter((x) => x.motivo !== null || x.coleta.latOrigem == null);

  console.log(`\nColetas a reprocessar: ${suspeitas.length}`);

  for (const { coleta: col, motivo } of suspeitas) {
    const rotulo = motivo ? motivo.origem : 'sem coordenada';

    const cep = await cepDoEndereco(col.enderecoOrigem);
    let c = cep ? await geocoding.geocodificar({ cep }) : null;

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
      console.log(`  coleta ${col.id} [${rotulo}]: não resolvida`);
      continue;
    }

    // Reprocessar para o mesmo ponto plantado não corrige nada e ainda daria a
    // impressão de sucesso no relatório.
    if (pontoPlantado(c.latitude, c.longitude)) {
      coletasFalha++;
      console.log(
        `  coleta ${col.id} [${rotulo}]: resultado caiu no mesmo ponto, ignorada`,
      );
      continue;
    }

    if (!dryRun) {
      await prisma.coleta.update({
        where: { id: col.id },
        data: { latOrigem: c.latitude, lngOrigem: c.longitude },
      });
    }
    coletasOk++;
    console.log(
      `  coleta ${col.id} [${rotulo}]: ${c.latitude}, ${c.longitude}` +
        (cep ? ` (cep ${cep})` : ' (coordenada do perfil)'),
    );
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
