import { Controller, Get } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { MateriaisService } from './materiais.service';

@ApiTags('Materiais')
@Controller('materiais')
export class MateriaisController {
  constructor(private readonly materiaisService: MateriaisService) {}

  @Get('tipos')
  getTipos() {
    return this.materiaisService.getTipos();
  }
}
