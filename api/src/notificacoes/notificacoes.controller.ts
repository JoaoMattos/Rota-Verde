import {
  Controller,
  Get,
  Patch,
  UseGuards,
  Req,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { NotificacoesService } from './notificacoes.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import type { Request } from 'express';

@ApiTags('Notificações')
@ApiBearerAuth()
@Controller('notificacoes')
@UseGuards(JwtAuthGuard)
export class NotificacoesController {
  constructor(private readonly notificacoesService: NotificacoesService) {}

  @Get()
  async findAll(@Req() req: Request) {
    const user = req.user as any;
    return this.notificacoesService.findByUser(user.id);
  }

  @Patch('mark-read')
  async markAllAsRead(@Req() req: Request) {
    const user = req.user as any;
    return this.notificacoesService.markAllAsRead(user.id);
  }
}
