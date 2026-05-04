import {
  Controller,
  Get,
  Patch,
  UseGuards,
  Req,
} from '@nestjs/common';
import { NotificacoesService } from './notificacoes.service.js';
import { JwtAuthGuard } from '../auth/jwt-auth.guard.js';
import type { Request } from 'express';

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
