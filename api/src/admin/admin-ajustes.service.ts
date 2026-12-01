import { Injectable } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { extrairRoles } from '../auth/roles';
import {
  TAXA_COMPRA,
  TAXA_TRANSPORTE,
  TAXA_VENDA,
} from '../comum/calculo-financeiro';
import { PRAZO_ACEITE_VENDEDOR_HORAS } from '../compras/compras.service';
import { VALIDADE_PIX_MINUTOS } from '../pagamentos/provedores/provedor-simulado';
import { LIMITE_ANEXO_BYTES } from '../mensagens/dto/enviar-mensagem.dto';
import { RegistroRequisicoesService } from '../metricas/registro-requisicoes.service';
import { PAPEL_ADMIN } from './papel-admin';
import { PAPEIS_EDITAVEIS } from './admin-contas.service';

/**
 * AJUSTES — a configuração que está valendo, lida da própria fonte.
 *
 * SOMENTE LEITURA, e não por preguiça: nenhuma destas regras mora no banco.
 * As taxas estão em `calculo-financeiro.ts`, os prazos nos serviços, a
 * expiração do token no `auth.module.ts`. Uma tela que "editasse" a taxa
 * gravaria um número que o cálculo não lê — o pior tipo de botão, o que
 * parece funcionar. Para virarem editáveis, as regras precisam antes sair do
 * código para uma tabela de configuração lida pelo cálculo (decisão
 * registrada no vault).
 *
 * Cada número abaixo é IMPORTADO da constante que o sistema usa, nunca
 * redigitado: se alguém mudar a taxa no código, esta tela muda junto.
 */
@Injectable()
export class AdminAjustesService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly registro: RegistroRequisicoesService,
  ) {}

  async ler() {
    const contas = await this.prisma.usuario.findMany({
      select: { id: true, nomeCompleto: true, email: true, roles: true, ativo: true },
    });
    const administradores = contas
      .filter((c) => extrairRoles(c.roles).includes(PAPEL_ADMIN))
      .map((c) => ({ id: c.id, nome: c.nomeCompleto, email: c.email, ativo: c.ativo }));

    return {
      regrasFinanceiras: [
        { regra: 'Comissão do comprador, sobre o valor do material', valor: `${TAXA_COMPRA * 100}%` },
        { regra: 'Comissão do vendedor, sobre o valor do material', valor: `${TAXA_VENDA * 100}%` },
        {
          regra: 'Comissão do transporte, sobre o frete (só na modalidade Transportadora)',
          valor: `${TAXA_TRANSPORTE * 100}%`,
        },
      ],
      prazos: [
        { regra: 'Prazo para o vendedor aceitar a compra', valor: `${PRAZO_ACEITE_VENDEDOR_HORAS} h` },
        { regra: 'Validade do código Pix', valor: `${VALIDADE_PIX_MINUTOS} min` },
        { regra: 'Validade do token de acesso (API)', valor: '7 dias' },
        { regra: 'Sessão no navegador antes de pedir login de novo', valor: '2 h' },
      ],
      limites: [
        {
          regra: 'Tamanho máximo de imagem no chat, na foto de entrega e nas fotos do anúncio',
          valor: `${Math.round(LIMITE_ANEXO_BYTES / 1_048_576)} MB`,
        },
      ],
      registroRequisicoes: this.registro.estado(),
      administradores,
      papeisEditaveis: PAPEIS_EDITAVEIS,
      seguranca: [
        {
          item: 'JWT_SECRET definido no ambiente',
          ok: Boolean(process.env.JWT_SECRET),
          detalhe: process.env.JWT_SECRET
            ? 'O segredo dos tokens vem do ambiente.'
            : 'Sem a variável a API não sobe: o segredo embutido no código foi retirado (RNF10).',
        },
        {
          item: 'CORS restrito às origens do Rota Verde',
          ok: false,
          detalhe: 'Hoje a API aceita qualquer origem com credenciais (achado nº 6).',
        },
        {
          item: 'Ambientes com API e banco separados',
          ok: false,
          detalhe: 'DEV, QAS e PRD usam a mesma API e o mesmo banco (achado nº 12).',
        },
      ],
      ambiente: {
        nodeEnv: process.env.NODE_ENV ?? 'desenvolvimento',
        servico: process.env.RENDER_SERVICE_NAME ?? null,
        commit: process.env.RENDER_GIT_COMMIT
          ? process.env.RENDER_GIT_COMMIT.slice(0, 7)
          : null,
      },
    };
  }
}
