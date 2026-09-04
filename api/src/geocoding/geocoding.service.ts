import { Injectable, Logger } from '@nestjs/common';

export interface EnderecoParaGeocodificar {
  endereco?: string | null;
  numero?: string | null;
  cep?: string | null;
  cidade?: string | null;
  estado?: string | null;
}

export interface Coordenadas {
  latitude: number;
  longitude: number;
}

/**
 * Converte endereço em coordenadas geográficas.
 *
 * Usa o Nominatim, serviço de busca do OpenStreetMap, escolhido por ser
 * gratuito e não exigir chave — mesma origem dos tiles já usados no mapa.
 *
 * A política de uso do Nominatim exige identificação do cliente e no máximo
 * uma requisição por segundo, ambas respeitadas aqui. Para volume maior, troque
 * `GEOCODING_URL` por uma instância própria ou por provedor comercial.
 */
@Injectable()
export class GeocodingService {
  private readonly logger = new Logger(GeocodingService.name);

  private readonly url =
    process.env.GEOCODING_URL ?? 'https://nominatim.openstreetmap.org/search';
  private readonly userAgent =
    process.env.GEOCODING_USER_AGENT ?? 'RotaVerde/1.0 (contato@rotaverde.app)';
  private readonly intervaloMinimoMs = Number(
    process.env.GEOCODING_INTERVALO_MS ?? 1100,
  );
  private readonly timeoutMs = Number(process.env.GEOCODING_TIMEOUT_MS ?? 8000);

  /** Evita repetir consulta do mesmo endereço dentro do processo. */
  private readonly cache = new Map<string, Coordenadas | null>();
  private readonly cacheMax = 500;

  /** Serializa as chamadas para respeitar o intervalo mínimo entre elas. */
  private fila: Promise<unknown> = Promise.resolve();
  private ultimaChamada = 0;

  /**
   * Monta a consulta a partir das partes do endereço.
   *
   * Retorna `null` quando não há informação suficiente — sem logradouro nem
   * CEP, qualquer resultado seria arbitrário.
   */
  private montarConsulta(e: EnderecoParaGeocodificar): string | null {
    const partes = [
      [e.endereco, e.numero].filter(Boolean).join(', '),
      e.cidade,
      e.estado,
      e.cep,
    ]
      .map((p) => (typeof p === 'string' ? p.trim() : ''))
      .filter((p) => p.length > 0);

    if (!e.endereco?.trim() && !e.cep?.trim()) {
      return null;
    }

    return [...partes, 'Brasil'].join(', ');
  }

  private async aguardarVez(): Promise<void> {
    const decorrido = Date.now() - this.ultimaChamada;
    const espera = this.intervaloMinimoMs - decorrido;
    if (espera > 0) {
      await new Promise((r) => setTimeout(r, espera));
    }
    this.ultimaChamada = Date.now();
  }

  private guardarNoCache(chave: string, valor: Coordenadas | null): void {
    if (this.cache.size >= this.cacheMax) {
      const primeira = this.cache.keys().next().value;
      if (primeira !== undefined) this.cache.delete(primeira);
    }
    this.cache.set(chave, valor);
  }

  /**
   * Devolve as coordenadas do endereço, ou `null` quando não for possível
   * determiná-las.
   *
   * Nunca lança: falha de rede, tempo esgotado ou endereço não encontrado
   * resultam em `null`, cabendo a quem chama decidir o que fazer. Geocodificação
   * é melhor-esforço e não deve derrubar um cadastro.
   */
  async geocodificar(
    e: EnderecoParaGeocodificar,
  ): Promise<Coordenadas | null> {
    const consulta = this.montarConsulta(e);
    if (!consulta) return null;

    const chave = consulta.toLowerCase();
    if (this.cache.has(chave)) {
      return this.cache.get(chave) ?? null;
    }

    const execucao = this.fila.then(async () => {
      await this.aguardarVez();

      const controller = new AbortController();
      const limite = setTimeout(() => controller.abort(), this.timeoutMs);

      try {
        const params = new URLSearchParams({
          q: consulta,
          format: 'json',
          limit: '1',
          countrycodes: 'br',
        });

        const resposta = await fetch(`${this.url}?${params}`, {
          headers: { 'User-Agent': this.userAgent, 'Accept-Language': 'pt-BR' },
          signal: controller.signal,
        });

        if (!resposta.ok) {
          this.logger.warn(
            `Geocodificação respondeu ${resposta.status} para "${consulta}"`,
          );
          return null;
        }

        const dados = (await resposta.json()) as Array<{
          lat?: string;
          lon?: string;
        }>;

        const primeiro = Array.isArray(dados) ? dados[0] : undefined;
        if (!primeiro?.lat || !primeiro?.lon) return null;

        const latitude = Number(primeiro.lat);
        const longitude = Number(primeiro.lon);

        if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) {
          return null;
        }

        return { latitude, longitude };
      } catch (erro) {
        const motivo = erro instanceof Error ? erro.message : String(erro);
        this.logger.warn(`Falha ao geocodificar "${consulta}": ${motivo}`);
        return null;
      } finally {
        clearTimeout(limite);
      }
    });

    // A fila segue adiante mesmo se esta execução falhar.
    this.fila = execucao.catch(() => undefined);

    const resultado = await execucao;
    this.guardarNoCache(chave, resultado);
    return resultado;
  }
}
