import { Controller, Get } from '@nestjs/common';
import { MateriaisService } from './materiais.service.js';

@Controller('materiais')
export class MateriaisController {
  constructor(private readonly materiaisService: MateriaisService) {}

  @Get('tipos')
  getTipos() {
    return this.materiaisService.getTipos();
  }
}
