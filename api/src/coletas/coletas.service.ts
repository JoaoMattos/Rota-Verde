import {
  Injectable,
  Logger,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { GeocodingService } from '../geocoding/geocoding.service';
import { FreteService } from '../frete/frete.service';
import { ComprasService } from '../compras/compras.service';
import { PagamentosService } from '../pagamentos/pagamentos.service';
import { MensagensSistemaService } from '../mensagens/mensagens-sistema.service';
import type { MensagemEvento } from '@prisma/client';
import { TIPOS_LOGISTICA } from './dto/create-coleta.dto';
import {
  AVISO_FOTOS_DEMAIS,
  AVISO_SEM_FOTO,
  MAXIMO_FOTOS_POR_ANUNCIO,
  problemaDaFoto,
  resumirFotosParaLista,
} from './fotos-do-anuncio';
import { modosDasJanelas } from '../comum/modo-transporte';
import {
  calcularFechamento,
  fechamentoEmReais,
  type TipoLogisticaFinanceiro,
} from '../comum/calculo-financeiro';
import type { ColetaStatus } from '@prisma/client';

/** A mesma lista do DTO, como `string[]`, para comparar com valor vindo do banco. */
const MODALIDADES: readonly string[] = TIPOS_LOGISTICA;

@Injectable()
export class ColetasService {
  private readonly logger = new Logger(ColetasService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly geocoding: GeocodingService,
    // A sugestão de frete é calculada chamando o serviço direto, sem dar uma
    // volta por HTTP: a regra mora só no backend e o cálculo é puro.
    private readonly frete: FreteService,
    // A expiração da compra tem uma implementação só, a de compras. Este serviço
    // mantinha uma cópia que divergia dela.
    private readonly compras: ComprasService,
    // O pagamento é o portão do processo, e esta rota mexe no status por fora
    // do fluxo de compra. Quem sabe se existe valor em custódia é o módulo de
    // pagamentos — perguntar a ele evita uma segunda definição de "pago" aqui.
    private readonly pagamentos: PagamentosService,
    // SEM forwardRef, pelo mesmo critério já escrito no cabeçalho deste
    // módulo: MensagensModule não importa módulo nenhum, então não há ciclo.
    private readonly mensagensSistema: MensagensSistemaService,
  ) {}

  /**
   * Devolve o pagamento em custódia da coleta, ou `null` quando não há nenhum.
   *
   * `exigirPagamentoEmCustodia` é a forma que o módulo de pagamentos expõe, e
   * ela lança quando não acha. Aqui as duas ações precisam do fato nos dois
   * sentidos — `start_transit` só anda com pagamento, `cancel` só anda sem ele —
   * e cada uma escreve o seu próprio texto de recusa. Por isso a ausência é
   * traduzida em `null` em vez de virar exceção: `BadRequest` é o único motivo
   * pelo qual aquele método falha, e reaproveitá-lo mantém a definição de
   * "dinheiro em custódia" num lugar só.
   */
  private async pagamentoEmCustodia(coletaId: number) {
    try {
      return await this.pagamentos.exigirPagamentoEmCustodia(coletaId);
    } catch (erro) {
      if (erro instanceof BadRequestException) return null;
      throw erro;
    }
  }

  /**
   * A união dos `tiposLogistica` de todas as janelas — inclusive as já
   * reservadas, porque a modalidade que o card anuncia não muda quando um
   * horário é tomado.
   *
   * É derivada na leitura de propósito: o card não tem coluna de modalidades,
   * para não existirem duas fontes da mesma verdade livres para divergir.
   *
   * Sai sempre na ordem canônica, para a tela não receber a mesma lista
   * embaralhada conforme a ordem em que as janelas foram cadastradas.
   */
  private unirModalidades(
    janelas: Array<{ tiposLogistica?: unknown }> | null | undefined,
  ): string[] {
    const encontradas = new Set<string>();
    // Array.isArray, e nao `?? []`: o que chega aqui pode ser qualquer coisa que
    // o Prisma devolva, inclusive o objeto de criacao aninhada quando a consulta
    // nao pediu `include`. Percorrer isso com for..of lanca, e derrubaria a
    // criacao de uma coleta valida por causa de um campo acessorio.
    for (const janela of Array.isArray(janelas) ? janelas : []) {
      for (const tipo of this.lerTiposLogistica(janela?.tiposLogistica)) {
        encontradas.add(tipo);
      }
    }
    return MODALIDADES.filter((tipo) => encontradas.has(tipo));
  }

  /**
   * `tipos_logistica` é coluna JSON. O Prisma devolve o array já convertido, mas
   * linha gravada como texto volta string — e uma linha herdada em formato
   * antigo não pode derrubar a listagem inteira.
   */
  private lerTiposLogistica(valor: unknown): string[] {
    let bruto = valor;
    if (typeof bruto === 'string') {
      try {
        bruto = JSON.parse(bruto);
      } catch {
        return [];
      }
    }
    if (!Array.isArray(bruto)) return [];
    return bruto.filter((t): t is string => typeof t === 'string');
  }

  async findAll(filters: {
    status?: ColetaStatus;
    gerador_id?: number;
    page?: number;
    limit?: number;
  }) {
    const { status, gerador_id, page = 1, limit = 20 } = filters;
    const skip = (page - 1) * limit;

    const where: any = { ativo: true };
    if (status) where.status = status;
    if (gerador_id) where.geradorId = gerador_id;

    const [coletas, total] = await Promise.all([
      this.prisma.coleta.findMany({
        where,
        include: {
          gerador: {
            select: {
              id: true,
              nomeCompleto: true,
              avatarUrl: true,
              cidade: true,
              estado: true,
            },
          },
          materiais: true,
          // Só os tipos: a lista não precisa das janelas em si, precisa da união
          // delas para dizer ao comprador o que o card aceita.
          disponibilidades: {
            select: { tiposLogistica: true },
          },
          _count: {
            select: { mensagens: true, negociacoes: true },
          },
        },
        orderBy: { criadoEm: 'desc' },
        skip,
        take: limit,
      }),
      this.prisma.coleta.count({ where }),
    ]);

    // As janelas saem da resposta depois de somadas: entraram só para calcular a
    // união, e devolvê-las pela metade (sem dia nem hora) confundiria quem lê.
    //
    // `freteSugerido` sai junto porque esta rota é pública. A sugestão é
    // registro interno para calibrar a fórmula, e uma página de vinte cards
    // entrega vinte pares (materiais, valor sugerido) de uma vez — o bastante
    // para remontar por fora a tabela de parâmetros que POST /frete/sugestao é
    // autenticado justamente para não distribuir. O valor continua onde
    // interessa: na leitura do card e na resposta da criação, para o dono.
    //
    // `fotos` da COLETA sai pelos dois motivos de uma vez. É a prova de
    // recebimento que o comprador anexa ao concluir — foto de dentro da casa
    // ou do galpão de alguém, numa rota que qualquer um lê sem login — e são
    // até 2 MB por imagem que nenhuma tela lê desta lista (a web e o app
    // tiram a miniatura de `materiais[].fotos`, nunca daqui).
    //
    // E as fotos do ANÚNCIO, as dos materiais, chegam resumidas: só a primeira
    // do anúncio, com o total ao lado (ver `resumirFotosParaLista`). As outras
    // vêm na leitura do card.
    const data = coletas.map(
      ({ disponibilidades, freteSugerido, fotos, materiais, ...coleta }) => {
        const resumo = resumirFotosParaLista(materiais);
        return {
          ...coleta,
          materiais: resumo.materiais,
          totalDeFotos: resumo.totalDeFotos,
          modalidadesEntrega: this.unirModalidades(disponibilidades),
          ...this.transporteDoCard(coleta, disponibilidades),
        };
      },
    );

    return {
      data,
      meta: {
        total,
        page,
        limit,
        totalPages: Math.ceil(total / limit),
      },
    };
  }

  async findById(id: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id },
      include: {
        gerador: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
            email: true,
            telefone: true,
            cidade: true,
            estado: true,
          },
        },
        comprador: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
            cidade: true,
            estado: true,
          },
        },
        transportadora: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
          },
        },
        materiais: true,
        disponibilidades: true,
        negociacoes: {
          orderBy: { criadoEm: 'desc' },
        },
        avaliacoes: {
          include: {
            avaliador: {
              select: { id: true, nomeCompleto: true, avatarUrl: true },
            },
          },
        },
      },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Expiração verificada no request, porque o cron pode estar parado.
    //
    // Quem executa é o serviço de compras: havia aqui uma segunda cópia da mesma
    // rotina, com a sua própria notificação, e as duas já tinham começado a
    // divergir. A condição de entrada continua a mesma de antes — só nos status
    // em que a bola está com o comprador — para esta rota não passar a expirar
    // coleta que antes ela não expirava.
    const noPrazoDoComprador = ['negociando', 'agendada'].includes(coleta.status);
    if (coleta.expiraEm && new Date() > coleta.expiraEm && noPrazoDoComprador) {
      const expirou = await this.compras.verificarExpiracao(id);
      if (expirou) return this.findById(id);
    }

    return {
      ...coleta,
      modalidadesEntrega: this.unirModalidades(coleta.disponibilidades),
      ...this.transporteDoCard(coleta, coleta.disponibilidades),
    };
  }

  /**
   * Quem faz o transporte e quanto o comprador paga em cada modalidade.
   *
   * `modosTransporte` são os modos das janelas (terceiro, comprador, vendedor;
   * ver `comum/modo-transporte.ts`), derivados na leitura como
   * `modalidadesEntrega`, sem coluna própria.
   *
   * `previaFechamento` existe para o checkout mudar o total NA HORA em que o
   * comprador responde "Você tem transporte próprio?", sem a tela refazer a
   * conta: a comissão e o frete saem de `calculo-financeiro`, o mesmo lugar
   * que depois cobra e registra. É só prévia — o valor definitivo continua
   * sendo o de `definirLogistica` e da cobrança. Sem preço (só propostas,
   * antes do aceite) não há o que prever, e a prévia vem nula.
   */
  private transporteDoCard(
    coleta: { precoFinal?: unknown; precoSugerido?: unknown; precoFrete?: unknown },
    janelas: Array<{ tiposLogistica?: unknown }> | null | undefined,
  ) {
    const preco = coleta.precoFinal ?? coleta.precoSugerido;
    const linha = (tipo: TipoLogisticaFinanceiro) => {
      const f = fechamentoEmReais(
        calcularFechamento(preco, coleta.precoFrete, tipo),
      );
      return {
        valorMaterial: f.valorMaterial,
        freteCobrado: f.freteCobrado,
        comissaoComprador: f.comissaoComprador,
        totalComprador: f.totalComprador,
      };
    };

    return {
      modosTransporte: modosDasJanelas(janelas, (v) => this.lerTiposLogistica(v)),
      previaFechamento:
        preco === null || preco === undefined
          ? null
          : {
              retirada: linha('retirada'),
              entrega_gerador: linha('entrega_gerador'),
              terceirizada: linha('terceirizada'),
            },
    };
  }

  /**
   * Regra condicional do diagrama de venda: os modelos com preço exigem o
   * valor; o modelo somente-propostas não admite preço nenhum.
   *
   * Fica no serviço, e não no DTO, porque depende da relação entre dois campos.
   */
  private validarPreco(coletaData: any): void {
    const comPreco = ['fixo', 'fixo_negociavel'].includes(coletaData.modeloPreco);
    const preco = coletaData.precoSugerido;

    if (comPreco && (preco === null || preco === undefined)) {
      throw new BadRequestException(
        `O modelo de preço '${coletaData.modeloPreco}' exige que você informe o valor.`,
      );
    }

    if (!comPreco && preco !== null && preco !== undefined) {
      throw new BadRequestException(
        'O modelo somente-propostas não aceita preço definido. Remova o valor ou troque o modelo.',
      );
    }
  }

  /**
   * Recusa o card cuja união de modalidades é vazia.
   *
   * O DTO já exige ao menos uma modalidade por janela, mas a união é o que o
   * comprador enxerga e é calculada aqui — a checagem existe para o card não ser
   * publicado num estado em que ninguém consegue comprá-lo, descoberto só lá na
   * frente, na hora de agendar.
   */
  private validarModalidades(disponibilidades: any[]): void {
    if (this.unirModalidades(disponibilidades).length === 0) {
      throw new BadRequestException(
        'Informe ao menos uma modalidade de entrega nas janelas de data e hora.',
      );
    }
  }

  /**
   * RF09: o anúncio só é publicado com ao menos uma foto do resíduo.
   *
   * O DTO já confere o mesmo na rota HTTP; repetir aqui é o padrão do anexo do
   * chat — o DTO protege a rota, e esta conferência protege qualquer outro
   * caminho que chame `create`. A regra é do anúncio inteiro (somando os
   * materiais), e cada foto passa pela conferência exata de tipo e tamanho.
   *
   * Devolve as fotos de cada material já aparadas, na ordem em que vieram,
   * para a gravação não repetir a leitura.
   */
  private validarFotos(materiais: any[] | undefined): string[][] {
    const porMaterial = (Array.isArray(materiais) ? materiais : []).map((m) =>
      Array.isArray(m?.fotos) ? (m.fotos as unknown[]) : [],
    );
    const todas = porMaterial.flat();

    if (todas.length === 0) throw new BadRequestException(AVISO_SEM_FOTO);
    if (todas.length > MAXIMO_FOTOS_POR_ANUNCIO) {
      throw new BadRequestException(AVISO_FOTOS_DEMAIS);
    }

    for (const foto of todas) {
      const problema = problemaDaFoto(foto);
      if (problema) throw new BadRequestException(problema);
    }

    return porMaterial.map((fotos) => fotos.map((f) => String(f).trim()));
  }

  /**
   * Congela, ao lado do preço que o vendedor escolheu, o frete que o sistema
   * sugeriu naquele instante.
   *
   * Os parâmetros da fórmula foram arbitrados, não medidos: é a diferença
   * acumulada entre o sugerido e o cobrado que vai permitir recalibrá-los com
   * dado real. Por isso a sugestão é registro, não regra — uma falha no cálculo
   * não pode impedir a publicação do card, já que o valor que vale para a
   * operação é o que o vendedor informou.
   */
  private sugerirFrete(
    materiais: any[],
    cepOrigem?: string,
    quantidadeEstimada?: string,
  ): number | null {
    try {
      // A quantidade aproximada vai junto pelo mesmo motivo que vai na tela:
      // sem ela, o que fica gravado seria a conta com o peso padrão, diferente
      // da sugestão que o vendedor viu.
      const { valorSugerido } = this.frete.sugerir({
        materiais: (materiais ?? []).map((m: any) => ({
          categoria: m.categoria,
          quantidadeEstimadaKg: m.quantidadeEstimadaKg ?? null,
        })),
        cepOrigem: cepOrigem ?? null,
        quantidadeEstimada: quantidadeEstimada ?? null,
      });
      return valorSugerido;
    } catch (erro: any) {
      this.logger.warn(
        `Não foi possível congelar a sugestão de frete: ${erro?.message ?? erro}`,
      );
      return null;
    }
  }

  /**
   * Determina as coordenadas de origem da coleta.
   *
   * `latOrigem` e `lngOrigem` são obrigatórios no modelo, então a criação
   * precisa de um valor confiável. A ordem de tentativa é:
   *
   * 1. coordenadas enviadas explicitamente, quando válidas;
   * 2. geocodificação do endereço informado na coleta;
   * 3. coordenadas do próprio gerador, gravadas no cadastro.
   *
   * Esgotadas as três, a criação é recusada — antes o cliente preenchia com um
   * ponto fixo de Belo Horizonte, o que jogava toda coleta no mesmo lugar do
   * mapa e tornava a busca por proximidade inútil.
   */
  private async resolverOrigem(
    userId: number,
    coletaData: any,
  ): Promise<{ latitude: number; longitude: number }> {
    const informada = this.coordenadaValida(
      coletaData.latOrigem,
      coletaData.lngOrigem,
    );
    if (informada) {
      // Estes três registros existem porque, por semanas, foi impossível saber
      // de fora qual ramo produziu a coordenada — e era sempre o ramo errado.
      this.logger.log(
        `Origem da coleta: coordenada informada pelo cliente (${informada.latitude}, ${informada.longitude})`,
      );
      return informada;
    }

    const geocodificada = await this.geocoding.geocodificar({
      endereco: coletaData.enderecoOrigem,
      cep: coletaData.cepOrigem,
      cidade: coletaData.cidadeOrigem,
      estado: coletaData.estadoOrigem,
    });
    if (geocodificada) {
      this.logger.log(
        `Origem da coleta: geocodificada do cep ${coletaData.cepOrigem ?? 'ausente'} ` +
          `(${geocodificada.latitude}, ${geocodificada.longitude})`,
      );
      return geocodificada;
    }

    const gerador = await this.prisma.usuario.findUnique({
      where: { id: userId },
      select: { latitude: true, longitude: true },
    });
    const doGerador = this.coordenadaValida(
      gerador?.latitude,
      gerador?.longitude,
    );
    if (doGerador) {
      this.logger.warn(
        `Origem da coleta: recorreu ao perfil do gerador ${userId} ` +
          `(${doGerador.latitude}, ${doGerador.longitude}) — geocodificação não resolveu`,
      );
      return doGerador;
    }

    throw new BadRequestException(
      'Não foi possível determinar a localização do endereço informado. ' +
        'Revise o endereço da coleta ou atualize o endereço do seu perfil.',
    );
  }

  /**
   * Aceita apenas coordenadas numéricas dentro dos limites geográficos e fora
   * da origem exata, que costuma indicar valor não preenchido.
   */
  private coordenadaValida(
    lat: unknown,
    lng: unknown,
  ): { latitude: number; longitude: number } | null {
    const latitude = Number(lat);
    const longitude = Number(lng);

    if (!Number.isFinite(latitude) || !Number.isFinite(longitude)) return null;
    if (latitude === 0 && longitude === 0) return null;
    if (latitude < -90 || latitude > 90) return null;
    if (longitude < -180 || longitude > 180) return null;

    return { latitude, longitude };
  }

  async create(userId: number, data: any) {
    // `cepOrigem` sai junto porque não é coluna da tabela: serve só para
    // geocodificar. Deixá-lo em `coletaData` faria o Prisma recusar a gravação.
    //
    // `ativo` e `compradorId` saem e são DESCARTADOS: o anúncio nasce ativo e
    // sem comprador. O DTO já não os declara, mas este serviço grava o resto
    // do corpo como veio, e quem o chamar por fora da rota não pode publicar
    // um anúncio já vendido a alguém.
    const {
      materiais,
      disponibilidades,
      cepOrigem,
      ativo: _ativo,
      compradorId: _compradorId,
      ...coletaData
    } = data;

    this.validarPreco(coletaData);
    this.validarModalidades(disponibilidades);
    const fotosPorMaterial = this.validarFotos(materiais);

    const origem = await this.resolverOrigem(userId, {
      ...coletaData,
      cepOrigem,
    });
    coletaData.latOrigem = origem.latitude;
    coletaData.lngOrigem = origem.longitude;

    const freteSugerido = this.sugerirFrete(
      materiais,
      cepOrigem,
      coletaData.quantidadeEstimada,
    );

    const coleta = await this.prisma.coleta.create({
      data: {
        // `precoFrete` chega junto de `coletaData` e é o valor que vale para a
        // operação; `freteSugerido` entra ao lado só como registro do que a
        // fórmula propôs.
        ...coletaData,
        geradorId: userId,
        freteSugerido,
        formasPagamento: coletaData.formasPagamento || undefined,
        materiais: materiais?.length
          ? {
              // As fotos vão como LISTA. Antes ia o texto `'[]'`, que a coluna
              // JSON guardava como string — é por isso que quem lê ainda
              // aceita os dois formatos.
              create: materiais.map((m: any, i: number) => ({
                categoria: m.categoria,
                descricao: m.descricao,
                quantidadeEstimadaKg: m.quantidadeEstimadaKg,
                precoPorKg: m.precoPorKg,
                fotos: fotosPorMaterial[i],
              })),
            }
          : undefined,
        // Sem ternário de lista vazia: o DTO exige ao menos uma janela e
        // `validarModalidades` já recusou o que não tem modalidade nenhuma. O
        // default silencioso de `['retirada']` saiu daqui justamente por
        // inventar uma modalidade que o vendedor não escolheu.
        disponibilidades: {
          create: disponibilidades.map((d: any) => ({
            dia: new Date(d.dia),
            horaInicio: new Date(`1970-01-01T${d.horaInicio}`),
            horaFim: new Date(`1970-01-01T${d.horaFim}`),
            tiposLogistica: d.tiposLogistica,
          })),
        },
      },
      include: {
        materiais: true,
        disponibilidades: true,
        gerador: {
          select: {
            id: true,
            nomeCompleto: true,
            avatarUrl: true,
          },
        },
      },
    });

    // A resposta da criação já sai no mesmo formato da leitura, para a tela não
    // precisar recarregar o card só para descobrir as modalidades.
    return {
      ...coleta,
      modalidadesEntrega: this.unirModalidades(coleta.disponibilidades),
      ...this.transporteDoCard(coleta, coleta.disponibilidades),
    };
  }

  /**
   * A rede de segurança entre este serviço e o chat.
   *
   * `MensagensSistemaService.registrar` JÁ promete nunca lançar, e ainda assim
   * toda chamada daqui passa por este try. O motivo é o mesmo já escrito em
   * pagamentos.service.ts sobre a emissão de documentos: a promessa é DO OUTRO
   * SERVIÇO e pode ser quebrada numa refatoração distante daqui, e o efeito de
   * quebrá-la seria devolver erro ao vendedor por uma mudança de
   * status que JÁ aconteceu. Depender da promessa alheia
   * para não derrubar uma operação dessas é frágil demais para o preço de um
   * try/catch.
   *
   * O catch é silencioso AQUI, e não no sistema: quem registra a falha no log
   * é o próprio MensagensSistemaService. Logar de novo só duplicaria o ruído.
   */
  private async registrarNaConversa(
    coletaId: number,
    evento: MensagemEvento,
    texto: string,
    atorId?: number | null,
  ) {
    try {
      await this.mensagensSistema.registrar(coletaId, evento, texto, atorId);
    } catch {
      // Intencionalmente engolido. Ver o bloco acima.
    }
  }

  async updateStatus(
    id: number,
    userId: number,
    action: string,
    data?: any,
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Só quem participa da operação pode mover o seu status. Sem esta
    // verificação, qualquer autenticado aprovava, cancelava ou finalizava
    // coleta alheia, e ainda contornava todo o fluxo de compra.
    const participantes = [
      coleta.geradorId,
      coleta.compradorId,
      coleta.transportadoraId,
    ].filter((p): p is number => p !== null);

    if (!participantes.includes(userId)) {
      throw new ForbiddenException(
        'Apenas os participantes da coleta podem alterar o seu status',
      );
    }

    // Esta rota é uma segunda máquina de estados, anterior ao fluxo de compra:
    // 'approve' leva direto a 'agendada' e 'complete' direto a 'finalizada', sem
    // passar por aceite, logística nem pagamento. Assim que existe comprador, a
    // operação corre pelo fluxo de compra, e essas duas ações viram uma porta
    // dos fundos para finalizar uma venda que ninguém pagou.
    //
    // 'start_transit' não entra nesta lista porque é por ele que a tela do
    // vendedor põe a carga na rua; ele tem o seu próprio portão, logo abaixo.
    if (coleta.compradorId && ['approve', 'complete'].includes(action)) {
      throw new BadRequestException(
        `Esta coleta já tem comprador definido: use o fluxo de compra para avançar. ` +
          `A ação '${action}' pularia o pagamento.`,
      );
    }

    const statusTransitions: Record<string, { from: ColetaStatus[]; to: ColetaStatus }> = {
      approve: {
        from: ['disponivel', 'negociando'],
        to: 'agendada',
      },
      start_transit: {
        from: ['agendada'],
        to: 'em_transito',
      },
      complete: {
        from: ['agendada', 'em_transito'],
        to: 'finalizada',
      },
      cancel: {
        from: ['disponivel', 'negociando', 'agendada'],
        to: 'cancelada',
      },
      negotiate: {
        from: ['disponivel'],
        to: 'negociando',
      },
    };

    const transition = statusTransitions[action];
    if (!transition) {
      throw new BadRequestException(`Ação inválida: ${action}`);
    }

    if (!transition.from.includes(coleta.status)) {
      throw new BadRequestException(
        `Não é possível executar '${action}' no status atual '${coleta.status}'`,
      );
    }

    // O pagamento é o portão do processo: o vendedor aceita, o comprador
    // escolhe o transporte, o comprador paga, e só então a entrega anda.
    //
    // Sem este bloqueio a carga ia para a rua sem cobrança nenhuma, e daí a
    // coleta morria: em 'em_transito' a logística não pode mais ser definida, a
    // cobrança não pode mais ser aberta, a entrega exige um pagamento que já não
    // existe e 'cancel' não sai desse status. Quem clicasse primeiro decidia se
    // o pagamento aconteceria — e quem clica primeiro é o vendedor.
    if (action === 'start_transit' && !(await this.pagamentoEmCustodia(id))) {
      throw new BadRequestException(
        'A entrega só começa depois que o comprador paga. Esta coleta ainda não ' +
          'tem valor em custódia: aguarde a confirmação do pagamento em Minhas Compras.',
      );
    }

    // Cancelar por aqui só troca o status — não devolve dinheiro. Com valor em
    // custódia o cancelamento prenderia para sempre o que o comprador já pagou,
    // sem tela nenhuma para reavê-lo.
    //
    // O caminho legítimo é o do fluxo de compra, que estorna antes de devolver a
    // coleta ao mercado. A mensagem diz por onde sair, senão o usuário fica
    // batendo no botão que não funciona.
    if (action === 'cancel' && (await this.pagamentoEmCustodia(id))) {
      throw new BadRequestException(
        'Esta coleta tem pagamento em custódia e não pode ser cancelada por aqui: ' +
          'o valor ficaria preso. Use a desistência da compra, em Minhas Compras, ou ' +
          'a recusa do vendedor — esses caminhos estornam o comprador antes de cancelar.',
      );
    }

    const updateData: any = { status: transition.to };

    if (action === 'complete') {
      updateData.finalizadaEm = new Date();
    }

    if (action === 'cancel') {
      updateData.canceladaEm = new Date();
      updateData.motivoCancelamento = data?.motivo || null;
    }

    // `compradorId` e `precoFinal` não se gravam mais aqui. Esta é a rota de
    // status, e nada além do status (e dos carimbos da própria transição) é
    // assunto dela: quem define comprador e preço é o fluxo de compra, que é
    // onde a conta do dinheiro é fechada. Enquanto ficaram neste ponto,
    // qualquer participante podia mandá-los no corpo de um 'start_transit' e
    // reescrever o preço de uma compra já paga — o valor cobrado do comprador
    // deixava de bater com o valor gravado na coleta.

    const updated = await this.prisma.coleta.update({
      where: { id },
      data: updateData,
      include: {
        materiais: true,
        gerador: {
          select: { id: true, nomeCompleto: true },
        },
      },
    });

    // OS EVENTOS DESTA ROTA SAEM DAQUI, DEPOIS DO UPDATE, E NÃO DE UM
    // `status: 'em_transito'` PROCURADO NO ARQUIVO.
    //
    // Vale escrever porque já custou tempo a alguém: nesta rota a transição
    // não é atribuição literal nenhuma. Ela é uma LINHA DA TABELA
    // `statusTransitions` acima, aplicada por este único `update`. Quem
    // procurar por `status: 'em_transito'` neste arquivo não acha nada e
    // conclui, errado, que ninguém escreve esse status. Então os eventos se
    // penduram no ponto por onde toda transição passa — aqui — e são
    // escolhidos pela AÇÃO, que é o que o usuário de fato pediu.
    //
    // Depois do update, de propósito: se a escrita da mensagem falhar, a
    // mudança de status já está feita e a resposta sai igual.
    if (action === 'start_transit') {
      await this.registrarNaConversa(
        id,
        'transporte_a_caminho',
        'O material saiu para entrega e está a caminho. Quando chegar, o comprador confirma o recebimento em Minhas Compras.',
        userId,
      );
    }

    if (action === 'cancel') {
      // `data` chega como `any` nesta rota. O motivo é texto livre vindo do
      // corpo da requisição e vai DIRETO para dentro de uma frase lida por
      // outra pessoa: lê-lo com tipo, e não do `any`, é o mínimo — e o
      // `trim` evita a frase terminar em "Motivo:" seguido de nada quando
      // alguém manda espaços em branco.
      const motivo = motivoDoCorpo(data);
      await this.registrarNaConversa(
        id,
        'compra_cancelada',
        motivo
          ? `Esta coleta foi cancelada. Motivo: ${motivo}`
          : 'Esta coleta foi cancelada.',
        userId,
      );
    }

    return updated;
  }

  // ============================================================
  // DISPONIBILIDADES (Sprint 2)
  // ============================================================

  async listarDisponibilidades(coletaId: number) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    const disponibilidades = await this.prisma.disponibilidade.findMany({
      where: {
        coletaId,
        reservado: false,
      },
      orderBy: [{ dia: 'asc' }, { horaInicio: 'asc' }],
    });

    return { data: disponibilidades };
  }

  async cadastrarDisponibilidades(
    coletaId: number,
    userId: number,
    disponibilidades: Array<{
      dia: string;
      horaInicio: string;
      horaFim: string;
      tiposLogistica: string[];
    }>,
  ) {
    const coleta = await this.prisma.coleta.findUnique({
      where: { id: coletaId },
    });

    if (!coleta || !coleta.ativo) {
      throw new NotFoundException('Coleta não encontrada');
    }

    // Só o gerador (dono da coleta) pode cadastrar disponibilidades
    if (coleta.geradorId !== userId) {
      throw new ForbiddenException('Apenas o dono da coleta pode cadastrar disponibilidades');
    }

    if (!disponibilidades || disponibilidades.length === 0) {
      throw new BadRequestException('Informe pelo menos uma disponibilidade');
    }

    // Validar e criar disponibilidades
    const criadas = await Promise.all(
      disponibilidades.map(async (d) => {
        if (!d.dia || !d.horaInicio || !d.horaFim) {
          throw new BadRequestException('Cada disponibilidade precisa de dia, horaInicio e horaFim');
        }

        // A rota não tem DTO, então a modalidade é validada aqui. Antes um campo
        // ausente virava `['retirada']` em silêncio, e o card passava a anunciar
        // uma modalidade que o vendedor nunca escolheu — e que ele só descobria
        // quando o comprador aparecia para retirar.
        const tipos = this.lerTiposLogistica(d.tiposLogistica);
        if (tipos.length === 0) {
          throw new BadRequestException(
            'Cada disponibilidade precisa de ao menos uma modalidade em tiposLogistica',
          );
        }

        const invalido = tipos.find((t) => !MODALIDADES.includes(t));
        if (invalido) {
          throw new BadRequestException(
            `tiposLogistica aceita: ${MODALIDADES.join(', ')}`,
          );
        }

        return this.prisma.disponibilidade.create({
          data: {
            coletaId,
            dia: new Date(d.dia),
            horaInicio: new Date(`1970-01-01T${d.horaInicio}`),
            horaFim: new Date(`1970-01-01T${d.horaFim}`),
            tiposLogistica: tipos,
          },
        });
      }),
    );

    return {
      message: `${criadas.length} disponibilidade(s) cadastrada(s)`,
      data: criadas,
    };
  }
}

/**
 * O motivo do cancelamento, lido do corpo da requisição com tipo e limpo.
 *
 * A rota de status recebe `data: any`. Este recorte existe por dois motivos:
 * tirar o `any` de uma string que vai ser MOSTRADA a outra pessoa na conversa,
 * e garantir que um motivo só de espaços conte como ausente, em vez de
 * produzir a frase "Esta coleta foi cancelada. Motivo: " com o fim faltando.
 */
function motivoDoCorpo(data: unknown): string | null {
  const bruto = (data as { motivo?: unknown } | undefined)?.motivo;
  if (typeof bruto !== 'string') return null;
  const limpo = bruto.trim();
  return limpo.length > 0 ? limpo : null;
}
