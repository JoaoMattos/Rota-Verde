// =============================================================
// SIMULAÇÃO DO BACKEND - BASE DE DADOS (SEM SQL)
// =============================================================
const mockDatabase = {
    users: [
        { id: 1, company_id: 1, full_name: 'Carlos (Empresa)', email: 'carlos@empresa.com', password: 'Senha@123', role: 'Empresa', cpf: null, cnpj: '11.111.111/0001-11', address: 'Rua da Empresa, 1, Centro', cep: '11111-111', number: '100', latitude: -19.9208, longitude: -43.9351 },
        { id: 2, company_id: 2, full_name: 'Fernanda (Coordenadora)', email: 'fernanda@coop.com', password: 'Senha@123', role: 'Coordenador', cpf: '222.222.222-22', cnpj: null, address: 'Rua da Coop, 2, Savassi', cep: '22222-222', number: '200', latitude: -19.9328, longitude: -43.9351 },
        { id: 3, company_id: 2, full_name: 'Joana (Cooperado)', email: 'joana@coop.com', password: 'Senha@123', role: 'Cooperado', cpf: '333.333.333-33', cnpj: null, address: 'Rua da Joana, 3, Buritis', cep: '33333-333', number: '300', latitude: -19.9744, longitude: -43.9654 },
        { id: 4, company_id: null, full_name: 'Ana (Pessoa Física)', email: 'ana@pessoa.com', password: 'Senha@123', role: 'Pessoa Fisica', cpf: '444.444.444-44', cnpj: null, address: 'Avenida do Contorno, 5000, Funcionários', cep: '44444-444', number: '5000', latitude: -19.9310, longitude: -43.9340 },
        { id: 5, company_id: null, full_name: 'Sr. Roberto', email: 'roberto@pistao.com', password: 'Senha@123', role: 'Pessoa Fisica', cpf: '111.222.333-44', cnpj: null, address: 'Rua das Oficinas, 45, Bairro Amazonas', cep: '30000-001', number: '45', latitude: -19.9488, longitude: -43.9872 },
        { id: 6, company_id: null, full_name: 'Mariana (Gerente)', email: 'mariana@sabor.com', password: 'Senha@123', role: 'Pessoa Fisica', cpf: '222.333.444-55', cnpj: null, address: 'Av. Afonso Pena, 2300, Funcionários', cep: '30000-002', number: '2300', latitude: -19.9299, longitude: -43.9328 },
        { id: 7, company_id: null, full_name: 'Síndico Marcos', email: 'marcos@flores.com', password: 'Senha@123', role: 'Pessoa Fisica', cpf: '333.444.555-66', cnpj: null, address: 'Rua dos Jardins, 700, Buritis', cep: '30000-003', number: '700', latitude: -19.9744, longitude: -43.9654 },
        { id: 8, company_id: null, full_name: 'Beatriz', email: 'beatriz@grafica.com', password: 'Senha@123', role: 'Pessoa Fisica', cpf: '444.555.666-77', cnpj: null, address: 'Rua Ceará, 150, Santa Efigênia', cep: '30000-004', number: '150', latitude: -19.9213, longitude: -43.9248 },
    ],
    companies: [
        { id: 1, name: 'Empresa Geradora Exemplo', type: 'Geradora' },
        { id: 2, name: 'Cooperativa Rota Verde', type: 'Cooperativa' },
        { id: 3, name: 'Oficina Mecânica Pistão', type: 'Geradora' },
        { id: 4, name: 'Restaurante Sabor Mineiro', type: 'Geradora' },
        { id: 5, name: 'Condomínio Residencial Flores', type: 'Geradora' },
        { id: 6, name: 'Gráfica Impressão Rápida', type: 'Geradora' },
    ],
    profiles: [
        {
            user_id: 1, sobre: 'Empresa geradora de resíduos industriais com foco em sustentabilidade e economia circular.', fundada_em: '2010-03-15', no_app_desde: '2024-06-01',
            certificados: ['ISO 14001:2015 - Gestão Ambiental', 'Licença Ambiental COPAM MG'],
            documentos: [
                { nome: 'Alvará de Funcionamento 2025', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
                { nome: 'Licença Ambiental COPAM', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
                { nome: 'Contrato Social', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
            ]
        },
        {
            user_id: 4, sobre: 'Moradora consciente que separa resíduos recicláveis para coleta.', fundada_em: null, no_app_desde: '2025-01-10',
            certificados: [],
            documentos: [
                { nome: 'Comprovante de Residência', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
            ]
        },
        {
            user_id: 5, sobre: 'Oficina mecânica especializada em veículos pesados. Gera resíduos metálicos e óleo usado regularmente.', fundada_em: '2005-08-20', no_app_desde: '2024-11-05',
            certificados: ['Cadastro Técnico Federal IBAMA', 'Certificado de Destinação de Óleo Usado'],
            documentos: [
                { nome: 'Alvará de Funcionamento', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
                { nome: 'Certificado IBAMA', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
                { nome: 'Plano de Gerenciamento de Resíduos', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
            ]
        },
        {
            user_id: 6, sobre: 'Restaurante de culinária mineira com compromisso ambiental. Separa vidros e orgânicos.', fundada_em: '2012-05-10', no_app_desde: '2024-09-15',
            certificados: ['Selo Verde BH', 'Alvará Sanitário VISA'],
            documentos: [
                { nome: 'Alvará Sanitário', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
                { nome: 'Certificado Selo Verde', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
            ]
        },
        {
            user_id: 7, sobre: 'Condomínio residencial com 120 unidades. Programa de coleta seletiva ativo desde 2023.', fundada_em: '2018-02-01', no_app_desde: '2024-08-20',
            certificados: ['Programa Lixo Zero BH'],
            documentos: [
                { nome: 'Ata de Assembleia - Coleta Seletiva', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
                { nome: 'Convenção do Condomínio', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
            ]
        },
        {
            user_id: 8, sobre: 'Gráfica de médio porte especializada em impressão offset. Gera grande volume de aparas de papel.', fundada_em: '2000-11-30', no_app_desde: '2024-07-12',
            certificados: ['FSC - Cadeia de Custódia', 'ISO 9001:2015'],
            documentos: [
                { nome: 'Certificado FSC', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
                { nome: 'Relatório Anual de Resíduos 2024', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
                { nome: 'Manual de Boas Práticas Ambientais', tipo: 'pdf', url: 'https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf' },
            ]
        },
    ],
    collections: [
        { collection_id: 1, company_id: 1, user_id: 1, status: 'Pendente', address: 'Av. Industrial, 100, Contagem', latitude: -19.9245, longitude: -43.9352, notes: 'Material em caçambas', cliente: "Carlos (Gestor)", empresa: "Indústria Metalúrgica Alfa", materiais: ["Metal (Aço)", "Papelão"], quantidade: "Aprox. 150kg", observacoes: "Acesso fácil para camiões." },
        { collection_id: 2, company_id: 1, user_id: 1, status: 'Agendada', scheduled_date: '2025-10-10', address: 'Rua do Comércio, 500, Centro', latitude: -19.9523, longitude: -43.9433, notes: 'Recolha nos fundos', cliente: "Gerente", empresa: "Supermercado Varejão", materiais: ["Papelão (caixas)"], quantidade: "Aprox. 80kg", observacoes: "Recolha nos fundos." },
        { collection_id: 3, company_id: 1, user_id: 1, status: 'Recolhida', scheduled_date: '2025-09-15', address: 'Av. Principal, 123, Savassi', latitude: -19.9190, longitude: -43.9386, notes: 'Recolha na portaria', cliente: "Ana (Recepção)", empresa: "Escritório Central", materiais: ["Papel Branco"], quantidade: "Aprox. 30kg", observacoes: "Recolha na portaria." },
        { collection_id: 4, company_id: 3, user_id: 5, status: 'Pendente', address: 'Rua das Oficinas, 45, Bairro Amazonas', latitude: -19.9488, longitude: -43.9872, notes: 'Tambores de óleo', cliente: "Sr. Roberto", empresa: "Oficina Mecânica Pistão", materiais: ["Metal (Latas)", "Óleo usado"], quantidade: "10 Tambores", observacoes: "Coletar apenas os tambores azuis." },
        { collection_id: 5, company_id: 4, user_id: 6, status: 'Pendente', address: 'Av. Afonso Pena, 2300, Funcionários', latitude: -19.9299, longitude: -43.9328, notes: 'Vidros de restaurante', cliente: "Mariana (Gerente)", empresa: "Restaurante Sabor Mineiro", materiais: ["Vidro (Garrafas)"], quantidade: "Aprox. 50kg", observacoes: "Coleta nos fundos, Cuidado: material frágil." },
        { collection_id: 6, company_id: 5, user_id: 7, status: 'Pendente', address: 'Rua dos Jardins, 700, Buritis', latitude: -19.9744, longitude: -43.9654, notes: 'Coleta seletiva condomínio', cliente: "Síndico Marcos", empresa: "Condomínio Residencial Flores", materiais: ["Plástico (PET)", "Papelão", "Vidro"], quantidade: "Aprox. 200kg", observacoes: "Coleta na guarita principal, às terças." },
        { collection_id: 7, company_id: 6, user_id: 8, status: 'Pendente', address: 'Rua Ceará, 150, Santa Efigênia', latitude: -19.9213, longitude: -43.9248, notes: 'Aparas de papel', cliente: "Beatriz", empresa: "Gráfica Impressão Rápida", materiais: ["Papel Branco (Aparas)"], quantidade: "Aprox. 120kg", observacoes: "Material enfardado. Acesso pela doca." },
        { collection_id: 8, company_id: null, user_id: 4, status: 'Pendente', address: 'Avenida do Contorno, 5000, Funcionários', latitude: -19.9310, longitude: -43.9340, notes: 'Garrafas PET e caixas', cliente: "Ana (Pessoa Física)", empresa: "Ana (Pessoa Física)", materiais: ["Plástico (PET)", "Papelão"], quantidade: "Aprox. 5kg", observacoes: "Deixar na portaria do prédio." },
    ],
    notifications: [
        { id: 1, type: 'new_collection', message: 'Nova coleta pendente: Oficina Pistão', time: 'Há 15 min', unread: true },
        { id: 2, type: 'route_completed', message: 'Joana (Cooperado) finalizou a rota #124', time: 'Há 3 horas', unread: true },
        { id: 3, type: 'system_alert', message: 'Manutenção agendada para 22/10 às 23:00', time: 'Ontem', unread: false },
        { id: 4, type: 'new_collection', message: 'Nova coleta pendente: Condomínio Flores', time: '2 dias atrás', unread: false },
        { id: 5, type: 'new_collection', message: 'Nova coleta pendente: Ana (Pessoa Física)', time: '3 dias atrás', unread: false },
    ],
    messages: [
        { id: 1, collection_id: 2, sender_role: 'Empresa', text: 'Sua coleta foi aprovada! Nossa equipe chegará em breve.', timestamp: '2025-10-09T10:00:00.000Z' },
        { id: 2, collection_id: 2, sender_role: 'Pessoa Fisica', text: 'Perfeito, obrigado!', timestamp: '2025-10-09T10:05:00.000Z' }
    ],
    materialTypes: [
        "Plástico (PET, Embalagens)",
        "Papel (Jornal, Revista)",
        "Papelão (Caixas)",
        "Vidro (Garrafas, Potes)",
        "Metal (Latas de Alumínio, Aço)",
        "Óleo de Cozinha Usado",
        "Eletrônicos (Pequeno porte)"
    ]
};

const mockRecoveryStore = {};
