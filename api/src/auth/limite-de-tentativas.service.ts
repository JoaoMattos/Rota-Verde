import { Injectable } from '@nestjs/common';

/**
 * LIMITE DE TENTATIVAS NAS ROTAS DE ACESSO (RNF12).
 *
 * Sem isto, `POST /auth/login` respondia a quantas senhas alguém quisesse
 * testar, e `POST /auth/verify-code` a quantos códigos de seis dígitos — um
 * milhão de combinações é pouco para um script. Quatro contadores, todos numa
 * janela deslizante de 15 minutos:
 *
 * 1. FALHAS POR E-MAIL E IP — 5. É o caso comum: alguém (ou um script) errando
 *    a senha da mesma conta a partir da mesma conexão. A sexta tentativa volta
 *    429 com o tempo de espera, e só a falha conta: quem acerta a senha zera o
 *    seu contador.
 *
 * 2. FALHAS POR E-MAIL, DE QUALQUER IP — 20. O IP é o `req.ip` que o Express
 *    resolve atrás do proxy da Render (`origemDaRequisicao` e
 *    `proxy-confiavel.ts`): o cliente já não escolhe o próprio IP pelo
 *    `X-Forwarded-For`, como escolhia antes. Mas quem tem muitas conexões de
 *    verdade (uma rede de máquinas, um punhado de proxies alugados) ainda
 *    troca de IP a cada tentativa e foge do contador 1. Este segundo teto
 *    segura a conta mesmo assim. O preço, aceito de propósito, é que um ataque
 *    desses também barra o dono da conta por até 15 minutos — melhor que
 *    deixar a senha dele à prova.
 *
 * 3. REQUISIÇÕES POR IP — 100, somando todas as rotas de /auth e contando as
 *    que dão certo. É o teto grosso contra quem martela cadastro, login e
 *    códigos de uma conexão só. Cem é folgado de propósito: uma turma inteira
 *    entrando pela rede da faculdade sai pelo mesmo IP.
 *
 * 4. SENHA ATUAL ERRADA NA TROCA DE SENHA, POR USUÁRIO — 5. `PATCH
 *    /auth/senha` confere a senha atual antes de trocar; sem teto, quem tem
 *    só o token de alguém (um celular destravado, um token vazado) testava
 *    senhas à vontade até achar a atual — e aí trocava a senha e expulsava o
 *    dono da conta. A conta é pelo id do usuário, que vem do token, e não pelo
 *    IP: o token é o mesmo de qualquer conexão. Trocar a senha com sucesso
 *    zera o contador.
 *
 * GUARDADO NA MEMÓRIA DO PROCESSO, sem banco e sem dependência nova. Basta
 * porque a API roda numa instância só (Render); se um dia forem várias, cada
 * uma contará por si, e o teto efetivo se multiplica pelo número delas. Uma
 * reinicialização zera os contadores — o que só devolve ao atacante as
 * tentativas de uma janela.
 */
export const JANELA_TENTATIVAS_MS = 15 * 60 * 1000;
export const MAXIMO_FALHAS_POR_EMAIL_E_IP = 5;
export const MAXIMO_FALHAS_POR_EMAIL = 20;
export const MAXIMO_REQUISICOES_POR_IP = 100;
export const MAXIMO_FALHAS_NA_TROCA_DE_SENHA = 5;

/** Que falha está sendo contada: senha no login, ou código de recuperação. */
export type TipoDeFalha = 'login' | 'codigo';

export interface Bloqueio {
  /** Qual dos quatro tetos barrou. */
  motivo: 'ip' | 'email_e_ip' | 'email' | 'usuario';
  /** Quanto falta para a próxima tentativa ser aceita, em milissegundos. */
  esperaMs: number;
  /** O texto que a tela mostra. */
  mensagem: string;
}

/**
 * Marcas de tempo por chave, só as da janela. Cada chave guarda no máximo
 * `maximo` marcas — o bastante para saber se o teto foi atingido e quando a
 * mais antiga sai da janela —, e o mapa inteiro tem teto de chaves, para um
 * script que inventa um e-mail ou um IP por tentativa não encher a memória.
 */
export class JanelaDeslizante {
  private readonly marcas = new Map<string, number[]>();

  constructor(
    private readonly maximo: number,
    private readonly janelaMs: number,
    private readonly maximoDeChaves = 10_000,
  ) {}

  private vivas(chave: string, agora: number): number[] {
    const todas = this.marcas.get(chave);
    if (!todas) return [];
    const vivas = todas.filter((t) => agora - t < this.janelaMs);
    if (vivas.length === 0) this.marcas.delete(chave);
    else if (vivas.length !== todas.length) this.marcas.set(chave, vivas);
    return vivas;
  }

  /** Quanto falta para caber mais uma; zero quando já cabe. */
  espera(chave: string, agora: number): number {
    const vivas = this.vivas(chave, agora);
    if (vivas.length < this.maximo) return 0;
    return Math.max(1, vivas[vivas.length - this.maximo] + this.janelaMs - agora);
  }

  registrar(chave: string, agora: number): void {
    const vivas = this.vivas(chave, agora);
    vivas.push(agora);
    while (vivas.length > this.maximo) vivas.shift();
    // Apaga e grava de novo para a chave ir para o fim da ordem de inserção:
    // é por essa ordem que a poda escolhe quem sai primeiro.
    this.marcas.delete(chave);
    this.marcas.set(chave, vivas);
    this.podar(agora);
  }

  limpar(chave: string): void {
    this.marcas.delete(chave);
  }

  /** Quantas chaves estão guardadas (para os testes do teto de memória). */
  get tamanho(): number {
    return this.marcas.size;
  }

  private podar(agora: number): void {
    if (this.marcas.size <= this.maximoDeChaves) return;
    for (const [chave, marcas] of this.marcas) {
      if (agora - marcas[marcas.length - 1] >= this.janelaMs) {
        this.marcas.delete(chave);
      }
    }
    // Ainda cheio: sai quem foi mexido há mais tempo. A chave sob ataque é a
    // que acabou de ser gravada, então é a última a sair.
    while (this.marcas.size > this.maximoDeChaves) {
      const maisAntiga = this.marcas.keys().next().value as string;
      this.marcas.delete(maisAntiga);
    }
  }
}

/** "1 minuto", "12 minutos": arredondado para cima, nunca "0 minutos". */
export function emMinutos(ms: number): string {
  const minutos = Math.max(1, Math.ceil(ms / 60_000));
  return minutos === 1 ? '1 minuto' : `${minutos} minutos`;
}

/** E-mail como chave: sem espaço e sem diferença de maiúsculas, como o banco compara. */
function chaveDoEmail(email: unknown): string | null {
  if (typeof email !== 'string') return null;
  const limpo = email.trim().toLowerCase();
  return limpo.length > 0 ? limpo.slice(0, 254) : null;
}

@Injectable()
export class LimiteDeTentativasService {
  private readonly requisicoesPorIp = new JanelaDeslizante(
    MAXIMO_REQUISICOES_POR_IP,
    JANELA_TENTATIVAS_MS,
  );
  private readonly falhasPorEmailEIp = new JanelaDeslizante(
    MAXIMO_FALHAS_POR_EMAIL_E_IP,
    JANELA_TENTATIVAS_MS,
  );
  private readonly falhasPorEmail = new JanelaDeslizante(
    MAXIMO_FALHAS_POR_EMAIL,
    JANELA_TENTATIVAS_MS,
  );
  private readonly falhasNaTrocaDeSenha = new JanelaDeslizante(
    MAXIMO_FALHAS_NA_TROCA_DE_SENHA,
    JANELA_TENTATIVAS_MS,
  );

  /**
   * Conta uma requisição do IP numa rota de /auth. Devolve o bloqueio quando
   * o IP já está no teto — e aí NÃO conta, senão quem insiste nunca sairia.
   */
  consumirIp(ip: string, agora = Date.now()): Bloqueio | null {
    const espera = this.requisicoesPorIp.espera(ip, agora);
    if (espera > 0) {
      return {
        motivo: 'ip',
        esperaMs: espera,
        mensagem:
          'Muitas tentativas de acesso a partir desta conexão. ' +
          `Tente de novo em ${emMinutos(espera)}.`,
      };
    }
    this.requisicoesPorIp.registrar(ip, agora);
    return null;
  }

  /**
   * O e-mail está barrado pelas falhas? Só consulta, não conta nada. Sem
   * e-mail no corpo não há o que conferir — o teto por IP continua valendo.
   */
  bloqueioPorFalhas(
    tipo: TipoDeFalha,
    email: unknown,
    ip: string,
    agora = Date.now(),
  ): Bloqueio | null {
    const conta = chaveDoEmail(email);
    if (!conta) return null;

    const esperaEmailEIp = this.falhasPorEmailEIp.espera(`${tipo}|${conta}|${ip}`, agora);
    const esperaEmail = this.falhasPorEmail.espera(`${tipo}|${conta}`, agora);
    const espera = Math.max(esperaEmailEIp, esperaEmail);
    if (espera === 0) return null;

    const quando = emMinutos(espera);
    return {
      motivo: esperaEmailEIp >= esperaEmail ? 'email_e_ip' : 'email',
      esperaMs: espera,
      mensagem:
        tipo === 'login'
          ? 'Muitas tentativas de entrar com este e-mail sem acertar a senha. ' +
            `Por segurança, o acesso ficou bloqueado: tente de novo em ${quando}.`
          : 'Muitas tentativas com código errado para este e-mail. ' +
            `Por segurança, tente de novo em ${quando}.`,
    };
  }

  /** Uma senha ou um código errado para este e-mail, a partir deste IP. */
  registrarFalha(
    tipo: TipoDeFalha,
    email: unknown,
    ip: string,
    agora = Date.now(),
  ): void {
    const conta = chaveDoEmail(email);
    if (!conta) return;
    this.falhasPorEmailEIp.registrar(`${tipo}|${conta}|${ip}`, agora);
    this.falhasPorEmail.registrar(`${tipo}|${conta}`, agora);
  }

  /**
   * Deu certo: zera as falhas DESTE e-mail NESTE IP. O contador do e-mail de
   * qualquer IP fica — quem acerta a própria senha não pode, de carona,
   * devolver as tentativas a um ataque que vem de outros lugares.
   */
  limparFalhas(tipo: TipoDeFalha, email: unknown, ip: string): void {
    const conta = chaveDoEmail(email);
    if (!conta) return;
    this.falhasPorEmailEIp.limpar(`${tipo}|${conta}|${ip}`);
  }

  /**
   * A troca de senha deste usuário está barrada? Só consulta. O id é o do
   * token (`req.user`), nunca um que venha no corpo.
   */
  bloqueioDaTrocaDeSenha(
    usuarioId: number,
    agora = Date.now(),
  ): Bloqueio | null {
    const espera = this.falhasNaTrocaDeSenha.espera(String(usuarioId), agora);
    if (espera === 0) return null;
    return {
      motivo: 'usuario',
      esperaMs: espera,
      mensagem:
        'Muitas tentativas de trocar a senha sem acertar a senha atual. ' +
        `Por segurança, a troca ficou bloqueada: tente de novo em ${emMinutos(espera)}.`,
    };
  }

  /** Uma senha atual errada na troca de senha deste usuário. */
  registrarFalhaNaTrocaDeSenha(usuarioId: number, agora = Date.now()): void {
    this.falhasNaTrocaDeSenha.registrar(String(usuarioId), agora);
  }

  /** A senha foi trocada: as tentativas erradas de antes deixam de contar. */
  limparFalhasNaTrocaDeSenha(usuarioId: number): void {
    this.falhasNaTrocaDeSenha.limpar(String(usuarioId));
  }
}
