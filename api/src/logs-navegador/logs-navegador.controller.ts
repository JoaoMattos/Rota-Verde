import { Body, Controller, HttpCode, Post, Req } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { JwtService } from '@nestjs/jwt';
import type { Request } from 'express';
import { origemDaRequisicao } from '../auditoria/auditoria.service';
import { RegistroNavegadorService } from '../metricas/registro-navegador.service';

/**
 * Por onde o front relata o que deu errado dentro do navegador.
 *
 * PÚBLICA de propósito: a tela pode quebrar antes do login, e uma sessão
 * vencida é justamente quando mais coisa falha. Se vier um token válido, ele
 * só serve para dizer QUEM estava usando — nunca é exigido, e token inválido
 * não recusa nada.
 *
 * Responde sempre 204, mesmo quando descarta tudo: o navegador não tem o que
 * fazer com um erro do próprio relatório de erros, e uma resposta diferente
 * por cota estourada ensinaria a quem abusa onde está o limite.
 *
 * O corpo é lido cru (`unknown`), sem DTO: a ValidationPipe recusaria o
 * envio inteiro por um campo torto, e aqui vale aproveitar o que der.
 * `RegistroNavegadorService.normalizar` faz a triagem item por item.
 */
@ApiTags('Registro do navegador')
@Controller('logs')
export class LogsNavegadorController {
  constructor(
    private readonly registro: RegistroNavegadorService,
    private readonly jwt: JwtService,
  ) {}

  @Post('navegador')
  @HttpCode(204)
  async receber(@Body() corpo: unknown, @Req() req: Request): Promise<void> {
    const origem = origemDaRequisicao(req);
    await this.registro.receber(corpo, {
      usuarioId: this.usuarioDoToken(req),
      ip: origem.ip,
      userAgent: origem.userAgent,
    });
  }

  private usuarioDoToken(req: Request): number | null {
    const cabecalho = req.headers?.authorization;
    const token =
      typeof cabecalho === 'string' && cabecalho.startsWith('Bearer ')
        ? cabecalho.slice(7).trim()
        : '';
    if (!token) return null;
    try {
      const payload = this.jwt.verify<{ sub?: unknown }>(token);
      return typeof payload?.sub === 'number' ? payload.sub : null;
    } catch {
      return null;
    }
  }
}
