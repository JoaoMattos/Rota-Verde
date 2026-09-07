import { NestFactory } from '@nestjs/core';
import { ValidationPipe } from '@nestjs/common';
import { AppModule } from './app.module';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  app.enableCors({
    origin: true,
    credentials: true,
  });

  // Validação de entrada em todas as rotas.
  //
  // `whitelist` descarta campos não declarados no DTO em vez de recusar a
  // requisição, para não quebrar clientes que enviem campos a mais. Também
  // impede que um corpo carregue atributos inesperados até o Prisma.
  //
  // `transform` converte os tipos primitivos conforme a declaração do DTO,
  // necessário porque o corpo chega como JSON sem tipagem.
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      transform: true,
      transformOptions: { enableImplicitConversion: true },
    }),
  );

  app.setGlobalPrefix('api');
  const port = process.env.PORT ?? 3000;
  await app.listen(port);
  console.log(`API rodando na porta ${port}`);
}
bootstrap();
