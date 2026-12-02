import { Controller, Get, Param } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { AppService } from './app.service';
import { PrismaService } from './prisma/prisma.service';
import { GeocodingService } from './geocoding/geocoding.service';

@ApiTags('Sistema')
@Controller()
export class AppController {
  constructor(
    private readonly appService: AppService,
    private readonly prisma: PrismaService,
    private readonly geocoding: GeocodingService,
  ) {}

  @Get()
  identificacao() {
    return this.appService.identificacao();
  }

  @Get('health')
  async health() {
    const result: any = { status: 'ok', timestamp: new Date().toISOString() };
    try {
      await this.prisma.$queryRaw`SELECT 1`;
      result.database = 'connected';
    } catch {
      // A mensagem do driver costuma trazer host e usuário do banco, então o
      // que vai para fora é só o estado.
      result.status = 'degraded';
      result.database = 'error';
    }
    return result;
  }

  /**
   * Relata qual provedor resolve um CEP e com que coordenada.
   *
   * Existe porque durante semanas foi impossível saber, de fora, se o servidor
   * estava executando o código publicado e se alcançava os provedores. Sem
   * isto, cada hipótese custava dias. Só leitura, sem efeito colateral.
   */
  @Get('diagnostico/cep/:cep')
  async diagnosticoCep(@Param('cep') cep: string) {
    return this.geocoding.diagnosticar(cep);
  }
}
