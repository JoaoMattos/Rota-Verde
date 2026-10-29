import {
  Controller,
  Delete,
  Get,
  Header,
  HttpCode,
  Patch,
  Param,
  Body,
  UseGuards,
  Req,
  ParseIntPipe,
} from '@nestjs/common';
import { UsersService } from './users.service';
import { ExclusaoDeContaService } from './exclusao-de-conta.service';
import { DadosPessoaisService } from './dados-pessoais.service';
import { ExcluirContaDto } from './dto/excluir-conta.dto';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { origemDaRequisicao } from '../auditoria/auditoria.service';
import type { Request } from 'express';

@Controller('users')
export class UsersController {
  constructor(
    private readonly usersService: UsersService,
    private readonly exclusaoDeConta: ExclusaoDeContaService,
    private readonly dadosPessoais: DadosPessoaisService,
  ) {}

  @UseGuards(JwtAuthGuard)
  @Get('me')
  async getMe(@Req() req: Request) {
    const user = req.user as any;
    return this.usersService.findById(user.id);
  }

  @UseGuards(JwtAuthGuard)
  @Patch('me')
  async updateMe(@Req() req: Request, @Body() data: Record<string, any>) {
    const user = req.user as any;
    return this.usersService.updateProfile(user.id, data);
  }

  /**
   * Exclui (anonimiza) a conta de quem está logado. Corpo `{ senha }`; senha
   * errada responde 403, nunca 401 (o aplicativo lê 401 como sessão vencida).
   * O que sai e o que fica está em ExclusaoDeContaService.
   */
  @UseGuards(JwtAuthGuard)
  @Delete('me')
  @HttpCode(204)
  async excluirMinhaConta(@Req() req: Request, @Body() dto: ExcluirContaDto) {
    const user = req.user as any;
    await this.exclusaoDeConta.excluir(
      user.id,
      dto.senha,
      origemDaRequisicao(req),
    );
  }

  /**
   * Exportação dos dados pessoais (LGPD, portabilidade). Uma por minuto por
   * conta. Declarada ANTES de `:id/profile` por ser literal; as duas têm
   * formatos diferentes e não se confundem, mas a regra de "literal antes de
   * parâmetro" evita pensar nisso na próxima rota.
   */
  @UseGuards(JwtAuthGuard)
  @Get('me/dados')
  @Header('Cache-Control', 'no-store')
  async meusDados(@Req() req: Request) {
    const user = req.user as any;
    return this.dadosPessoais.exportar(user.id, origemDaRequisicao(req));
  }

  @Get(':id/profile')
  async getPublicProfile(@Param('id', ParseIntPipe) id: number) {
    return this.usersService.getPublicProfile(id);
  }
}
