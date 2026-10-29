import { Module } from '@nestjs/common';
import { UsersController } from './users.controller';
import { UsersService } from './users.service';
import { ExclusaoDeContaService } from './exclusao-de-conta.service';
import { DadosPessoaisService } from './dados-pessoais.service';
import { BloqueiosModule } from '../bloqueios/bloqueios.module';

@Module({
  // Excluir a conta e exportar os dados passam pelos bloqueios da pessoa.
  imports: [BloqueiosModule],
  controllers: [UsersController],
  providers: [UsersService, ExclusaoDeContaService, DadosPessoaisService],
  exports: [UsersService],
})
export class UsersModule {}
