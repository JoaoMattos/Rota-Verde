import { BadRequestException, ValidationPipe } from '@nestjs/common';
import { AtualizarPerfilDto } from './atualizar-perfil.dto';

/**
 * `PATCH /users/me` passou a ter DTO. Antes o corpo cru ia ao Prisma: campo
 * desconhecido derrubava a rota com 500, e campo da tabela que ninguém
 * proibiu era gravado como veio. Aqui o pipe é o mesmo de `main.ts`.
 */
describe('AtualizarPerfilDto — PATCH /users/me', () => {
  const pipe = new ValidationPipe({
    whitelist: true,
    transform: true,
    transformOptions: { enableImplicitConversion: true },
  });

  const validar = (corpo: unknown) =>
    pipe.transform(corpo, { type: 'body', metatype: AtualizarPerfilDto });

  const mensagens = async (corpo: unknown): Promise<string> => {
    try {
      await validar(corpo);
      return '';
    } catch (e) {
      expect(e).toBeInstanceOf(BadRequestException);
      return JSON.stringify((e as BadRequestException).getResponse());
    }
  };

  it('aceita o corpo que a web manda', async () => {
    const r = await validar({
      nomeCompleto: 'Tiago Barros',
      email: 'tiago@exemplo.com',
      endereco: 'Rua das Flores, Centro, Belo Horizonte - MG',
      cep: '30130-000',
      numero: '100',
      sobre: 'Coleta de recicláveis.',
      telefone: '31999990000',
      latitude: -19.92,
      longitude: -43.94,
    });
    expect(r).toEqual({
      nomeCompleto: 'Tiago Barros',
      endereco: 'Rua das Flores, Centro, Belo Horizonte - MG',
      cep: '30130-000',
      numero: '100',
      sobre: 'Coleta de recicláveis.',
      telefone: '31999990000',
      latitude: -19.92,
      longitude: -43.94,
    });
  });

  it('aceita o corpo do app, com null para apagar', async () => {
    const r = await validar({
      cep: '13015-904',
      cidade: null,
      estado: null,
      latitude: null,
      longitude: null,
      endereco: 'Rua Barão de Jaguara',
      sobre: null,
    });
    expect(r).toMatchObject({ cidade: null, estado: null, sobre: null });
  });

  it('descarta em silêncio o que não é editável, em vez de 500', async () => {
    const r = await validar({
      nomeCompleto: 'X',
      campoQueNaoExiste: 1,
      email: 'outro@exemplo.com',
      roles: '["admin"]',
      cpf: '000.000.000-00',
      certificados: ['falso'],
      noAppDesde: '2000-01-01',
      senhaHash: 'x',
    });
    expect(Object.keys(r)).toEqual(['nomeCompleto']);
  });

  it.each([
    ['nome nulo', { nomeCompleto: null }, 'nome completo'],
    ['nome só com espaços', { nomeCompleto: '   ' }, 'informe o nome completo'],
    ['estado por extenso', { estado: 'Minas' }, 'sigla de duas letras'],
    ['latitude impossível', { latitude: 120 }, 'latitude inválida'],
    ['sobre longo demais', { sobre: 'a'.repeat(501) }, 'no máximo 500'],
    ['CEP longo demais', { cep: '30130-000-000' }, 'CEP deve ter no máximo'],
  ])('recusa %s com 400 e mensagem em português', async (_n, corpo, trecho) => {
    expect(await mensagens(corpo)).toContain(trecho);
  });
});
