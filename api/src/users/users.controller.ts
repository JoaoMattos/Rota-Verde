import {
  Controller,
  Get,
  Patch,
  Param,
  Body,
  UseGuards,
  Req,
  ParseIntPipe,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { UsersService } from './users.service';
import { JwtAuthGuard } from '../auth/jwt-auth.guard';
import { AtualizarPerfilDto } from './dto/atualizar-perfil.dto';
import type { Request } from 'express';

@ApiTags('Usuários')
@Controller('users')
export class UsersController {
  constructor(private readonly usersService: UsersService) {}

  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Get('me')
  async getMe(@Req() req: Request) {
    const user = req.user as any;
    return this.usersService.findById(user.id);
  }

  /**
   * Com DTO desde 30/11/2026: o corpo cru ia direto ao Prisma, e um campo
   * desconhecido virava 500. Ver `AtualizarPerfilDto`.
   */
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard)
  @Patch('me')
  async updateMe(@Req() req: Request, @Body() data: AtualizarPerfilDto) {
    const user = req.user as any;
    return this.usersService.updateProfile(user.id, data);
  }

  @Get(':id/profile')
  async getPublicProfile(@Param('id', ParseIntPipe) id: number) {
    return this.usersService.getPublicProfile(id);
  }
}
