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

interface DadosDoCep {
  bairro?: string | null;
  cidade?: string | null;
  estado?: string | null;
}

/**
 * Converte endereço em coordenadas geográficas.
 *
 * A estratégia é guiada pelo CEP, e não pelo texto do endereço, porque o
 * Nominatim praticamente não indexa logradouro brasileiro. Medido em 11/09/2026
 * contra endereços reais do sistema, a busca por texto devolveu lista vazia
 * para todos. Pior: recebendo o CEP solto como texto, respondia com confiança
 * um ponto no Rio Grande do Sul para um CEP de Belo Horizonte, interpretando o
 * sufixo como número de casa.
 *
 * Entre os serviços gratuitos de CEP, a AwesomeAPI é a única com precisão
 * intramunicipal. A BrasilAPI devolve o centroide do município: consultada em
 * 12/09/2026 com seis CEPs de bairros distintos de Belo Horizonte, respondeu a
 * mesma coordenada para todos. Serve como rede de segurança quando a primeira
 * não responde, nunca como preferência.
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

  private readonly cache = new Map<string, Coordenadas | null>();
  private readonly cacheMax = 500;

  /** Serializa as chamadas ao Nominatim para respeitar o intervalo mínimo. */
  private fila: Promise<unknown> = Promise.resolve();
  private ultimaChamada = 0;

  /**
   * Devolve as coordenadas do endereço, ou `null` quando não for possível
   * determiná-las.
   *
   * Nunca lança: falha de rede, tempo esgotado ou endereço não encontrado
   * resultam em `null`, cabendo a quem chama decidir o que fazer.
   */
  async geocodificar(e: EnderecoParaGeocodificar): Promise<Coordenadas | null> {
    const porCep = await this.resolverPorCep(e.cep);
    if (porCep) return porCep;

    return this.resolverPorTexto(e);
  }

  /**
   * Consulta cada provedor isoladamente e relata o que cada um respondeu.
   *
   * Ignora o cache de propósito: o valor de existir é revelar o que o servidor
   * consegue alcançar agora, e uma resposta guardada esconderia exatamente
   * isso. Só leitura, sem efeito colateral.
   */
  async diagnosticar(cepBruto: string) {
    const cep = this.normalizarCep(cepBruto);
    if (!cep) {
      return { erro: 'Informe um CEP com oito dígitos.' };
    }

    const sondar = async (
      nome: string,
      executar: () => Promise<{ coordenadas: Coordenadas | null } | null>,
    ) => {
      const inicio = Date.now();
      try {
        const r = await executar();
        return {
          provedor: nome,
          alcancavel: r !== null,
          coordenadas: r?.coordenadas ?? null,
          ms: Date.now() - inicio,
        };
      } catch (erro) {
        return {
          provedor: nome,
          alcancavel: false,
          coordenadas: null,
          ms: Date.now() - inicio,
          erro: erro instanceof Error ? erro.message : String(erro),
        };
      }
    };

    const provedores = [
      await sondar('awesomeapi', () => this.consultarAwesomeApi(cep)),
      await sondar('brasilapi', () => this.consultarBrasilApi(cep)),
    ];

    const vencedor = provedores.find((p) => p.coordenadas) ?? null;

    return {
      cep,
      provedores,
      escolhido: vencedor ? vencedor.provedor : null,
      coordenadas: vencedor ? vencedor.coordenadas : null,
    };
  }

  // ================= CAMINHO PRINCIPAL: CEP =================

  private normalizarCep(cep?: string | null): string | null {
    const digitos = (cep ?? '').replace(/\D/g, '');
    return digitos.length === 8 ? digitos : null;
  }

  private async resolverPorCep(
    cepBruto?: string | null,
  ): Promise<Coordenadas | null> {
    const cep = this.normalizarCep(cepBruto);
    if (!cep) return null;

    const chave = `cep:${cep}`;
    if (this.cache.has(chave)) return this.cache.get(chave) ?? null;

    // A AwesomeAPI resolve no nível do logradouro; a BrasilAPI, medida em
    // 12/09/2026 contra seis CEPs de Belo Horizonte — Barreiro, Centro,
    // Savassi, Pampulha, Buritis e Gameleira —, devolveu para todos eles a
    // mesma coordenada, -19.92083 e -43.93778. É o centroide do município, e
    // por isso ela só entra quando a primeira não responde: dentro de uma
    // cidade, sua resposta empilha toda oferta no mesmo ponto.
    const awesome = await this.consultarAwesomeApi(cep);
    if (awesome?.coordenadas) {
      this.guardarNoCache(chave, awesome.coordenadas);
      return awesome.coordenadas;
    }

    const brasilApi = await this.consultarBrasilApi(cep);
    if (brasilApi?.coordenadas) {
      this.logger.warn(
        `CEP ${cep} resolvido apenas pela BrasilAPI; precisão de município`,
      );
      this.guardarNoCache(chave, brasilApi.coordenadas);
      return brasilApi.coordenadas;
    }

    // Último recurso antes de desistir: centroide do bairro pelo Nominatim,
    // que é ruim para logradouro mas aceitável para bairro e cidade.
    const dados = awesome?.dados ?? brasilApi?.dados ?? null;
    const centroide = dados ? await this.centroideDoBairro(dados) : null;

    this.guardarNoCache(chave, centroide);
    if (!centroide) {
      this.logger.warn(`Nenhum provedor resolveu o CEP ${cep}`);
    }
    return centroide;
  }

  private coordenadaValida(lat: unknown, lng: unknown): Coordenadas | null {
    const latitude = Number(lat);
    const longitude = Number(lng);
    if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return null;
    if (latitude === 0 && longitude === 0) return null;
    return { latitude, longitude };
  }

  private async buscarJson(url: string): Promise<any | null> {
    const controller = new AbortController();
    const limite = setTimeout(() => controller.abort(), this.timeoutMs);
    try {
      const resposta = await fetch(url, {
        headers: { 'User-Agent': this.userAgent, Accept: 'application/json' },
        signal: controller.signal,
      });
      if (!resposta.ok) return null;
      return await resposta.json();
    } catch (erro) {
      const motivo = erro instanceof Error ? erro.message : String(erro);
      this.logger.warn(`Falha ao consultar ${url}: ${motivo}`);
      return null;
    } finally {
      clearTimeout(limite);
    }
  }

  private async consultarBrasilApi(
    cep: string,
  ): Promise<{ coordenadas: Coordenadas | null; dados: DadosDoCep } | null> {
    const json = await this.buscarJson(
      `https://brasilapi.com.br/api/cep/v2/${cep}`,
    );
    if (!json) return null;

    const c = json?.location?.coordinates;
    return {
      coordenadas: this.coordenadaValida(c?.latitude, c?.longitude),
      dados: {
        bairro: json?.neighborhood ?? null,
        cidade: json?.city ?? null,
        estado: json?.state ?? null,
      },
    };
  }

  private async consultarAwesomeApi(
    cep: string,
  ): Promise<{ coordenadas: Coordenadas | null; dados: DadosDoCep } | null> {
    const json = await this.buscarJson(
      `https://cep.awesomeapi.com.br/json/${cep}`,
    );
    if (!json) return null;

    return {
      coordenadas: this.coordenadaValida(json?.lat, json?.lng),
      dados: {
        bairro: json?.district ?? null,
        cidade: json?.city ?? null,
        estado: json?.state ?? null,
      },
    };
  }

  /**
   * Ponto de referência da região, usado para arbitrar entre os provedores.
   *
   * O Nominatim é ruim para logradouro brasileiro, mas aceitável para bairro e
   * cidade, que é toda a precisão exigida aqui.
   */
  private async centroideDoBairro(d: DadosDoCep): Promise<Coordenadas | null> {
    const consultas: string[] = [];
    if (d.bairro && d.cidade) {
      consultas.push(
        [d.bairro, d.cidade, d.estado, 'Brasil'].filter(Boolean).join(', '),
      );
    }
    if (d.cidade) {
      consultas.push([d.cidade, d.estado, 'Brasil'].filter(Boolean).join(', '));
    }

    for (const consulta of consultas) {
      const coords = await this.consultarNominatim(consulta);
      if (coords) return coords;
    }
    return null;
  }

  // ================= ÚLTIMO RECURSO: TEXTO LIVRE =================

  private montarConsulta(e: EnderecoParaGeocodificar): string | null {
    // Sem logradouro não há o que consultar. O CEP de propósito não entra aqui:
    // solto no texto, o Nominatim o confunde com número de casa.
    if (!e.endereco?.trim()) return null;

    const partes = [
      [e.endereco, e.numero].filter(Boolean).join(', '),
      e.cidade,
      e.estado,
    ]
      .map((p) => (typeof p === 'string' ? p.trim() : ''))
      .filter((p) => p.length > 0);

    return [...partes, 'Brasil'].join(', ');
  }

  private async resolverPorTexto(
    e: EnderecoParaGeocodificar,
  ): Promise<Coordenadas | null> {
    const consulta = this.montarConsulta(e);
    if (!consulta) return null;

    const chave = consulta.toLowerCase();
    if (this.cache.has(chave)) return this.cache.get(chave) ?? null;

    const coords = await this.consultarNominatim(consulta);
    this.guardarNoCache(chave, coords);
    return coords;
  }

  // ================= NOMINATIM =================

  private async aguardarVez(): Promise<void> {
    const decorrido = Date.now() - this.ultimaChamada;
    const espera = this.intervaloMinimoMs - decorrido;
    if (espera > 0) await new Promise((r) => setTimeout(r, espera));
    this.ultimaChamada = Date.now();
  }

  /**
   * Consulta o Nominatim respeitando a política de uma requisição por segundo.
   * As chamadas entram numa fila para que o intervalo valha entre elas.
   */
  private async consultarNominatim(
    consulta: string,
  ): Promise<Coordenadas | null> {
    const execucao = this.fila.then(async () => {
      await this.aguardarVez();

      const params = new URLSearchParams({
        q: consulta,
        format: 'json',
        limit: '1',
        countrycodes: 'br',
      });

      const dados = await this.buscarJson(`${this.url}?${params}`);
      const primeiro = Array.isArray(dados) ? dados[0] : undefined;
      if (!primeiro) return null;

      return this.coordenadaValida(primeiro.lat, primeiro.lon);
    });

    this.fila = execucao.catch(() => undefined);
    return execucao;
  }

  private guardarNoCache(chave: string, valor: Coordenadas | null): void {
    if (this.cache.size >= this.cacheMax) {
      const primeira = this.cache.keys().next().value;
      if (primeira !== undefined) this.cache.delete(primeira);
    }
    this.cache.set(chave, valor);
  }
}
