import { PrismaClient } from '@prisma/client';


const prisma = new PrismaClient();

async function main() {
  console.log('Iniciando seed...');

  // 1. Empresas
  await prisma.empresa.createMany({
    data: [
      { id: 1, razaoSocial: 'Empresa Geradora Exemplo', cnpj: '11.111.111/0001-11', tipo: 'geradora' },
      { id: 2, razaoSocial: 'Cooperativa Rota Verde', cnpj: '22.222.222/0001-22', tipo: 'cooperativa' },
      { id: 3, razaoSocial: 'Oficina Mecânica Pistão', cnpj: '33.333.333/0001-33', tipo: 'geradora' },
      { id: 4, razaoSocial: 'Restaurante Sabor Mineiro', cnpj: '44.444.444/0001-44', tipo: 'geradora' },
      { id: 5, razaoSocial: 'Condomínio Residencial Flores', cnpj: '55.555.555/0001-55', tipo: 'geradora' },
      { id: 6, razaoSocial: 'Gráfica Impressão Rápida', cnpj: '66.666.666/0001-66', tipo: 'geradora' },
    ],
  });
  console.log('Empresas criadas');

  // 2. Usuários
  const usuarios = [
    { id: 1, empresaId: 1, nomeCompleto: 'Carlos (Empresa)', email: 'carlos@empresa.com', senhaHash: '$2b$10$placeholder_hash_carlos', cpf: null, cnpj: '11.111.111/0001-11', endereco: 'Rua da Empresa, 1, Centro', cep: '11111-111', numero: '100', latitude: -19.9208, longitude: -43.9351, roles: JSON.stringify(['gerador']), sobre: 'Empresa geradora de resíduos industriais.', fundadaEm: new Date('2010-03-15') },
    { id: 2, empresaId: 2, nomeCompleto: 'Fernanda (Coordenadora)', email: 'fernanda@coop.com', senhaHash: '$2b$10$placeholder_hash_fernanda', cpf: '222.222.222-22', cnpj: null, endereco: 'Rua da Coop, 2, Savassi', cep: '22222-222', numero: '200', latitude: -19.9328, longitude: -43.9351, roles: JSON.stringify(['coordenador']) },
    { id: 3, empresaId: 2, nomeCompleto: 'Joana (Cooperado)', email: 'joana@coop.com', senhaHash: '$2b$10$placeholder_hash_joana', cpf: '333.333.333-33', cnpj: null, endereco: 'Rua da Joana, 3, Buritis', cep: '33333-333', numero: '300', latitude: -19.9744, longitude: -43.9654, roles: JSON.stringify(['cooperado']) },
    { id: 4, empresaId: null, nomeCompleto: 'Ana (Pessoa Física)', email: 'ana@pessoa.com', senhaHash: '$2b$10$placeholder_hash_ana', cpf: '444.444.444-44', cnpj: null, endereco: 'Avenida do Contorno, 5000, Funcionários', cep: '44444-444', numero: '5000', latitude: -19.9310, longitude: -43.9340, roles: JSON.stringify(['gerador']), sobre: 'Moradora consciente que separa resíduos recicláveis.' },
    { id: 5, empresaId: null, nomeCompleto: 'Sr. Roberto', email: 'roberto@pistao.com', senhaHash: '$2b$10$placeholder_hash_roberto', cpf: '111.222.333-44', cnpj: null, endereco: 'Rua das Oficinas, 45, Bairro Amazonas', cep: '30000-001', numero: '45', latitude: -19.9488, longitude: -43.9872, roles: JSON.stringify(['gerador']) },
    { id: 6, empresaId: null, nomeCompleto: 'Mariana (Gerente)', email: 'mariana@sabor.com', senhaHash: '$2b$10$placeholder_hash_mariana', cpf: '222.333.444-55', cnpj: null, endereco: 'Av. Afonso Pena, 2300, Funcionários', cep: '30000-002', numero: '2300', latitude: -19.9299, longitude: -43.9328, roles: JSON.stringify(['gerador']) },
    { id: 7, empresaId: null, nomeCompleto: 'Síndico Marcos', email: 'marcos@flores.com', senhaHash: '$2b$10$placeholder_hash_marcos', cpf: '333.444.555-66', cnpj: null, endereco: 'Rua dos Jardins, 700, Buritis', cep: '30000-003', numero: '700', latitude: -19.9744, longitude: -43.9654, roles: JSON.stringify(['gerador']) },
    { id: 8, empresaId: null, nomeCompleto: 'Beatriz', email: 'beatriz@grafica.com', senhaHash: '$2b$10$placeholder_hash_beatriz', cpf: '444.555.666-77', cnpj: null, endereco: 'Rua Ceará, 150, Santa Efigênia', cep: '30000-004', numero: '150', latitude: -19.9213, longitude: -43.9248, roles: JSON.stringify(['gerador']) },
  ];

  for (const u of usuarios) {
    await prisma.usuario.create({ data: u as any });
  }
  console.log('Usuários criados');

  // 3. Coletas
  await prisma.coleta.createMany({
    data: [
      { id: 1, geradorId: 1, status: 'disponivel', enderecoOrigem: 'Av. Industrial, 100, Contagem', latOrigem: -19.9245, lngOrigem: -43.9352, observacoes: 'Material em caçambas.', quantidadeEstimada: 'Aprox. 150kg' },
      { id: 2, geradorId: 1, status: 'agendada', enderecoOrigem: 'Rua do Comércio, 500, Centro', latOrigem: -19.9523, lngOrigem: -43.9433, observacoes: 'Recolha nos fundos.', quantidadeEstimada: 'Aprox. 80kg', agendadaPara: new Date('2025-10-10T09:00:00') },
      { id: 3, geradorId: 1, status: 'finalizada', enderecoOrigem: 'Av. Principal, 123, Savassi', latOrigem: -19.9190, lngOrigem: -43.9386, observacoes: 'Recolha na portaria.', quantidadeEstimada: 'Aprox. 30kg', agendadaPara: new Date('2025-09-15T10:00:00'), finalizadaEm: new Date('2025-09-15T14:00:00') },
      { id: 4, geradorId: 5, status: 'disponivel', enderecoOrigem: 'Rua das Oficinas, 45, Bairro Amazonas', latOrigem: -19.9488, lngOrigem: -43.9872, observacoes: 'Tambores de óleo.', quantidadeEstimada: '10 Tambores' },
      { id: 5, geradorId: 6, status: 'disponivel', enderecoOrigem: 'Av. Afonso Pena, 2300, Funcionários', latOrigem: -19.9299, lngOrigem: -43.9328, observacoes: 'Vidros de restaurante.', quantidadeEstimada: 'Aprox. 50kg' },
      { id: 6, geradorId: 7, status: 'disponivel', enderecoOrigem: 'Rua dos Jardins, 700, Buritis', latOrigem: -19.9744, lngOrigem: -43.9654, observacoes: 'Coleta seletiva condomínio.', quantidadeEstimada: 'Aprox. 200kg' },
      { id: 7, geradorId: 8, status: 'disponivel', enderecoOrigem: 'Rua Ceará, 150, Santa Efigênia', latOrigem: -19.9213, lngOrigem: -43.9248, observacoes: 'Aparas de papel.', quantidadeEstimada: 'Aprox. 120kg' },
      { id: 8, geradorId: 4, status: 'disponivel', enderecoOrigem: 'Avenida do Contorno, 5000, Funcionários', latOrigem: -19.9310, lngOrigem: -43.9340, observacoes: 'Garrafas PET e caixas.', quantidadeEstimada: 'Aprox. 5kg' },
    ],
  });
  console.log('Coletas criadas');

  // 4. Materiais
  await prisma.material.createMany({
    data: [
      { coletaId: 1, categoria: 'metal', descricao: 'Metal (Aço)', quantidadeEstimadaKg: 100, precoPorKg: 1.50 },
      { coletaId: 1, categoria: 'papelao', descricao: 'Papelão', quantidadeEstimadaKg: 50, precoPorKg: 0.40 },
      { coletaId: 2, categoria: 'papelao', descricao: 'Papelão (caixas)', quantidadeEstimadaKg: 80, precoPorKg: 0.40 },
      { coletaId: 3, categoria: 'papel', descricao: 'Papel Branco', quantidadeEstimadaKg: 30, precoPorKg: 0.80 },
      { coletaId: 4, categoria: 'metal', descricao: 'Metal (Latas)', precoPorKg: 2.00 },
      { coletaId: 4, categoria: 'oleo', descricao: 'Óleo usado', precoPorKg: 0.50 },
      { coletaId: 5, categoria: 'vidro', descricao: 'Vidro (Garrafas)', quantidadeEstimadaKg: 50, precoPorKg: 0.25 },
      { coletaId: 6, categoria: 'plastico', descricao: 'Plástico (PET)', quantidadeEstimadaKg: 80, precoPorKg: 1.20 },
      { coletaId: 6, categoria: 'papelao', descricao: 'Papelão', quantidadeEstimadaKg: 70, precoPorKg: 0.40 },
      { coletaId: 6, categoria: 'vidro', descricao: 'Vidro', quantidadeEstimadaKg: 50, precoPorKg: 0.25 },
      { coletaId: 7, categoria: 'papel', descricao: 'Papel Branco (Aparas)', quantidadeEstimadaKg: 120, precoPorKg: 0.80 },
      { coletaId: 8, categoria: 'plastico', descricao: 'Plástico (PET)', quantidadeEstimadaKg: 3, precoPorKg: 1.20 },
      { coletaId: 8, categoria: 'papelao', descricao: 'Papelão', quantidadeEstimadaKg: 2, precoPorKg: 0.40 },
    ],
  });
  console.log('Materiais criados');

  // 5. Notificações
  await prisma.notificacao.createMany({
    data: [
      { usuarioId: 2, tipo: 'nova_coleta', titulo: 'Nova coleta pendente', mensagem: 'Nova coleta pendente: Oficina Pistão', lida: false },
      { usuarioId: 2, tipo: 'rota_concluida', titulo: 'Rota finalizada', mensagem: 'Joana (Cooperado) finalizou a rota #124', lida: false },
      { usuarioId: 2, tipo: 'alerta_sistema', titulo: 'Manutenção agendada', mensagem: 'Manutenção agendada para 22/10 às 23:00', lida: true },
    ],
  });
  console.log('Notificações criadas');

  // 6. Mensagens
  await prisma.mensagem.createMany({
    data: [
      { coletaId: 2, remetenteId: 1, texto: 'Sua coleta foi aprovada! Nossa equipe chegará em breve.', lida: true },
      { coletaId: 2, remetenteId: 4, texto: 'Perfeito, obrigado!', lida: true },
    ],
  });
  console.log('Mensagens criadas');

  console.log('Seed concluído com sucesso!');
}

main()
  .catch((e) => {
    console.error('Erro no seed:', e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
