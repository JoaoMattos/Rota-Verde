-- =============================================================
-- ROTA VERDE — Script DDL Completo para MySQL 8 (migrado de PostgreSQL 16 + PostGIS)
-- Marketplace de coleta de resíduos recicláveis
-- Modelos de negócio: B2B, B2C e C2C
--
-- Autor: Equipe Rota Verde
-- Descrição: Schema completo com todas as entidades, constraints,
--            indexes, triggers, seed data e comentários.
--
-- NOTA IMPORTANTE — Modelos de Negócio:
--   B2B (Empresa → Empresa): Gerador com empresa_id → Comprador com empresa_id
--   B2C (Empresa → Pessoa):  Gerador PF (empresa_id nulo) → Comprador PJ
--   C2C (Pessoa → Pessoa):   Gerador PF (empresa_id nulo) → Comprador PF
--   O campo empresa_id no USUARIO é SEMPRE OPCIONAL (pode ser nulo).
--   Uma pessoa física (CPF) pode vender e comprar resíduos sem vínculo
--   com nenhuma empresa.
-- =============================================================

-- =============================================
-- 0. CONFIGURAÇÕES INICIAIS
-- =============================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- =============================================
-- 1. TIPOS ENUMERADOS
-- (MySQL usa ENUM inline nas colunas — não há CREATE TYPE)
-- =============================================


-- =============================================
-- 2. TABELAS PRINCIPAIS
-- =============================================

-- -----------------------------------------
-- 2.1 EMPRESA
-- Empresa cadastrada no sistema (geradora, cooperativa, compradora ou transportadora).
-- -----------------------------------------
CREATE TABLE empresa (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    razao_social    VARCHAR(255) NOT NULL,
    nome_fantasia   VARCHAR(255),
    cnpj            VARCHAR(18) NOT NULL UNIQUE COMMENT 'Formato: 00.000.000/0000-00',
    email           VARCHAR(255),
    telefone        VARCHAR(20),
    endereco        VARCHAR(500),
    cep             VARCHAR(10),
    numero          VARCHAR(20),
    cidade          VARCHAR(100),
    estado          VARCHAR(2),
    latitude        DOUBLE,
    longitude       DOUBLE,
    localizacao     POINT SRID 4326 COMMENT 'Ponto geográfico SRID 4326 (WGS84) para queries espaciais',
    tipo            ENUM('geradora','cooperativa','compradora','transportadora') NOT NULL,
    certificados    JSON DEFAULT ('[]') COMMENT 'Array de certificados ambientais e de qualidade',
    area_atuacao    VARCHAR(255) COMMENT 'Para transportadoras: região de atuação',
    veiculos        JSON COMMENT 'Frota: [{tipo, placa, capacidade_kg}]',
    ativo           BOOLEAN NOT NULL DEFAULT TRUE,
    deletado_em     DATETIME,
    criado_em       DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em   DATETIME NOT NULL DEFAULT NOW()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Empresa cadastrada no sistema. Pode ser geradora, cooperativa, compradora ou transportadora.';

-- -----------------------------------------
-- 2.2 USUARIO
-- Usuário do sistema. Pode ter múltiplos roles (PF pode ser gerador e comprador).
-- Vinculado OPCIONALMENTE a uma empresa (empresa_id pode ser nulo).
-- Modelos suportados: B2B, B2C e C2C.
-- PF (pessoa física) pode operar sem vínculo com empresa.
-- -----------------------------------------
CREATE TABLE usuario (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id      INTEGER COMMENT 'FK para empresa. OPCIONAL (nulo para PF sem vínculo). Suporta modelos B2B, B2C e C2C.',
    nome_completo   VARCHAR(255) NOT NULL,
    email           VARCHAR(255) NOT NULL UNIQUE,
    senha_hash      VARCHAR(255) NOT NULL COMMENT 'Hash bcrypt da senha. Nunca armazenar senha em texto plano.',
    cpf             VARCHAR(14) UNIQUE COMMENT 'Formato: 000.000.000-00 (nullable para PJ)',
    cnpj            VARCHAR(18) UNIQUE COMMENT 'Formato: 00.000.000/0000-00 (nullable para PF)',
    telefone        VARCHAR(20),
    endereco        VARCHAR(500),
    cep             VARCHAR(10),
    numero          VARCHAR(20),
    complemento     VARCHAR(255),
    cidade          VARCHAR(100),
    estado          VARCHAR(2),
    latitude        DOUBLE,
    longitude       DOUBLE,
    localizacao     POINT SRID 4326 COMMENT 'Ponto geográfico para queries espaciais',
    roles           JSON NOT NULL DEFAULT ('["gerador"]') COMMENT 'Array de roles. Um usuário pode acumular múltiplos papéis (ex: gerador + comprador).',
    avatar_url      VARCHAR(500),
    sobre           TEXT COMMENT 'Descrição/bio do usuário',
    fundada_em      DATE COMMENT 'Data de fundação (para empresas)',
    no_app_desde    DATE NOT NULL DEFAULT (CURDATE()),
    certificados    JSON DEFAULT ('[]'),
    documentos      JSON COMMENT 'JSON com documentos do usuário: [{nome, tipo, url}]',
    ativo           BOOLEAN NOT NULL DEFAULT TRUE,
    deletado_em     DATETIME,
    criado_em       DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em   DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: PF deve ter CPF, PJ deve ter CNPJ. Empresa_id é sempre opcional.
    CONSTRAINT chk_usuario_documento CHECK (cpf IS NOT NULL OR cnpj IS NOT NULL),
    CONSTRAINT fk_usuario_empresa FOREIGN KEY (empresa_id) REFERENCES empresa(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Usuário do sistema (B2B/B2C/C2C). empresa_id é OPCIONAL. PF pode ser gerador E comprador sem empresa.';

-- -----------------------------------------
-- 2.3 COLETA
-- Entidade central do marketplace. Representa uma coleta de resíduos recicláveis.
-- Pertence a um gerador e opcionalmente a um comprador.
-- -----------------------------------------
CREATE TABLE coleta (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    gerador_id          INTEGER NOT NULL,
    comprador_id        INTEGER,
    transportadora_id   INTEGER,
    status              ENUM('disponivel','negociando','agendada','em_transito','finalizada','cancelada') NOT NULL DEFAULT 'disponivel',
    modelo_preco        ENUM('fixo','negociavel') NOT NULL DEFAULT 'fixo',
    preco_sugerido      DECIMAL(12, 2),
    preco_final         DECIMAL(12, 2),
    endereco_origem     VARCHAR(500) NOT NULL,
    lat_origem          DOUBLE NOT NULL,
    lng_origem          DOUBLE NOT NULL,
    localizacao_origem  POINT SRID 4326 COMMENT 'Ponto de origem para queries espaciais (raio, distância)',
    endereco_destino    VARCHAR(500),
    lat_destino         DOUBLE,
    lng_destino         DOUBLE,
    localizacao_destino POINT SRID 4326 COMMENT 'Ponto de destino',
    tipo_logistica      ENUM('retirada','entrega_gerador','terceirizada'),
    observacoes         TEXT,
    fotos               JSON DEFAULT ('[]') COMMENT 'URLs das fotos/evidências',
    quantidade_estimada VARCHAR(100) COMMENT 'Quantidade estimada em texto livre. Ex: "Aprox. 150kg"',
    agendada_para       DATETIME,
    finalizada_em       DATETIME,
    cancelada_em        DATETIME,
    motivo_cancelamento TEXT,
    ativo               BOOLEAN NOT NULL DEFAULT TRUE,
    deletado_em         DATETIME,
    criado_em           DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em       DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: preço final só existe se coleta foi finalizada ou agendada
    CONSTRAINT chk_coleta_preco_final CHECK (
        preco_final IS NULL OR status IN ('agendada', 'em_transito', 'finalizada')
    ),
    CONSTRAINT fk_coleta_gerador FOREIGN KEY (gerador_id) REFERENCES usuario(id) ON DELETE CASCADE,
    CONSTRAINT fk_coleta_comprador FOREIGN KEY (comprador_id) REFERENCES usuario(id) ON DELETE SET NULL,
    CONSTRAINT fk_coleta_transportadora FOREIGN KEY (transportadora_id) REFERENCES usuario(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Entidade central do marketplace. Ciclo: disponivel → negociando → agendada → em_transito → finalizada.';

-- -----------------------------------------
-- 2.4 MATERIAL
-- Material reciclável vinculado a uma coleta.
-- Contém tipo, quantidade estimada/real e preço por kg.
-- -----------------------------------------
CREATE TABLE material (
    id                      INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id               INTEGER NOT NULL,
    categoria               ENUM('plastico','papel','papelao','vidro','metal','oleo','eletronico','organico','outro') NOT NULL,
    descricao               VARCHAR(255) NOT NULL COMMENT 'Descrição legível do material. Ex: "Plástico (PET, Embalagens)"',
    quantidade_estimada_kg  DECIMAL(10, 2),
    quantidade_real_kg      DECIMAL(10, 2),
    preco_por_kg            DECIMAL(10, 2),
    fotos                   JSON DEFAULT ('[]'),
    criado_em               DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em           DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: quantidade real não pode ser negativa
    CONSTRAINT chk_material_qtd_positiva CHECK (
        (quantidade_estimada_kg IS NULL OR quantidade_estimada_kg >= 0) AND
        (quantidade_real_kg IS NULL OR quantidade_real_kg >= 0)
    ),
    CONSTRAINT chk_material_preco_positivo CHECK (preco_por_kg IS NULL OR preco_por_kg >= 0),
    CONSTRAINT fk_material_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Material reciclável vinculado a uma coleta. Preço por kg usado no cálculo do valor total.';

-- -----------------------------------------
-- 2.5 DISPONIBILIDADE
-- Slots de agendamento estilo passagem aérea.
-- Pertence a uma coleta e pode ser reservado temporariamente por 10 minutos.
-- -----------------------------------------
CREATE TABLE disponibilidade (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id       INTEGER NOT NULL,
    dia             DATE NOT NULL,
    hora_inicio     TIME NOT NULL,
    hora_fim        TIME NOT NULL,
    reservado       BOOLEAN NOT NULL DEFAULT FALSE,
    reservado_por   INTEGER,
    reservado_em    DATETIME COMMENT 'Timestamp da reserva. Se NOW() - reservado_em > 10 min e confirmado = false, slot é liberado.',
    confirmado      BOOLEAN NOT NULL DEFAULT FALSE COMMENT 'Reserva confirmada definitivamente',
    criado_em       DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em   DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: hora_fim deve ser posterior a hora_inicio
    CONSTRAINT chk_disponibilidade_horario CHECK (hora_fim > hora_inicio),
    -- Constraint: se reservado, deve ter reservado_por e reservado_em
    CONSTRAINT chk_disponibilidade_reserva CHECK (
        (reservado = FALSE) OR (reservado = TRUE AND reservado_por IS NOT NULL AND reservado_em IS NOT NULL)
    ),
    CONSTRAINT fk_disponibilidade_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    CONSTRAINT fk_disponibilidade_usuario FOREIGN KEY (reservado_por) REFERENCES usuario(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Slots de agendamento estilo passagem aérea. Reserva temporária de 10 min via Redis lock.';

-- -----------------------------------------
-- 2.6 NEGOCIACAO
-- Propostas e contra-propostas de preço entre comprador e gerador.
-- Expira automaticamente após 48 horas.
-- -----------------------------------------
CREATE TABLE negociacao (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id           INTEGER NOT NULL,
    proponente_id       INTEGER NOT NULL,
    valor_proposto      DECIMAL(12, 2) NOT NULL,
    justificativa       TEXT,
    status              ENUM('pendente','aceita','recusada','expirada','contra_proposta') NOT NULL DEFAULT 'pendente',
    rodada              INTEGER NOT NULL DEFAULT 1 COMMENT 'Número da rodada de negociação',
    negociacao_pai_id   INTEGER COMMENT 'Referência à proposta anterior. NULL se é a primeira proposta.',
    expira_em           DATETIME NOT NULL COMMENT 'Padrão: criado_em + 48h',
    respondida_em       DATETIME,
    criado_em           DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em       DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: valor proposto deve ser positivo
    CONSTRAINT chk_negociacao_valor_positivo CHECK (valor_proposto > 0),
    -- Constraint: expiração deve ser futura em relação à criação
    CONSTRAINT chk_negociacao_expiracao CHECK (expira_em > criado_em),
    CONSTRAINT fk_negociacao_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    CONSTRAINT fk_negociacao_proponente FOREIGN KEY (proponente_id) REFERENCES usuario(id) ON DELETE CASCADE,
    CONSTRAINT fk_negociacao_pai FOREIGN KEY (negociacao_pai_id) REFERENCES negociacao(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Negociação de preço. Suporta propostas e contra-propostas. Expira após 48h automaticamente.';

-- -----------------------------------------
-- 2.7 PROPOSTA_TRANSPORTE
-- Orçamentos de transportadoras para coletas que precisam de frete terceirizado.
-- -----------------------------------------
CREATE TABLE proposta_transporte (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id           INTEGER NOT NULL,
    transportadora_id   INTEGER NOT NULL,
    valor_frete         DECIMAL(12, 2) NOT NULL,
    prazo_estimado      VARCHAR(100) COMMENT 'Ex: "2 dias úteis"',
    observacoes         TEXT,
    status              ENUM('pendente','aceita','recusada','expirada') NOT NULL DEFAULT 'pendente',
    respondida_em       DATETIME,
    criado_em           DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em       DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: valor do frete deve ser positivo
    CONSTRAINT chk_proposta_frete_positivo CHECK (valor_frete > 0),
    CONSTRAINT fk_proposta_transporte_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    CONSTRAINT fk_proposta_transporte_transportadora FOREIGN KEY (transportadora_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Orçamentos de transportadoras. Comprador ou gerador escolhe a melhor proposta.';

-- -----------------------------------------
-- 2.8 ROTA
-- Rotas otimizadas para cooperados executarem coletas em campo.
-- Criada pelo coordenador e atribuída a um cooperado.
-- -----------------------------------------
CREATE TABLE rota (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    cooperado_id        INTEGER NOT NULL,
    coordenador_id      INTEGER NOT NULL,
    data_rota           DATE NOT NULL,
    status              ENUM('planejada','em_andamento','concluida','cancelada') NOT NULL DEFAULT 'planejada',
    distancia_total_km  DECIMAL(10, 2),
    tempo_estimado_min  INTEGER COMMENT 'Tempo estimado em minutos',
    pontos_ordenados    JSON COMMENT 'Waypoints ordenados [{lat, lng, coleta_id, ordem}]',
    observacoes         TEXT,
    iniciada_em         DATETIME,
    concluida_em        DATETIME,
    criado_em           DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em       DATETIME NOT NULL DEFAULT NOW(),

    CONSTRAINT fk_rota_cooperado FOREIGN KEY (cooperado_id) REFERENCES usuario(id) ON DELETE CASCADE,
    CONSTRAINT fk_rota_coordenador FOREIGN KEY (coordenador_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Rota otimizada para cooperados. Criada pelo coordenador com waypoints ordenados.';

-- -----------------------------------------
-- 2.9 ROTA_COLETA
-- Junction table entre Rota e Coleta.
-- Registra ordem de visita e dados de check-in/check-out com GPS e foto.
-- -----------------------------------------
CREATE TABLE rota_coleta (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    rota_id         INTEGER NOT NULL,
    coleta_id       INTEGER NOT NULL,
    ordem           INTEGER NOT NULL COMMENT 'Ordem de visita na rota',
    checkin_em      DATETIME,
    checkout_em     DATETIME,
    foto_checkin    VARCHAR(500) COMMENT 'URL da foto de check-in',
    foto_checkout   VARCHAR(500) COMMENT 'URL da foto de check-out',
    lat_checkin     DOUBLE,
    lng_checkin     DOUBLE,
    lat_checkout    DOUBLE,
    lng_checkout    DOUBLE,
    observacoes     TEXT,
    criado_em       DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em   DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: uma coleta aparece uma única vez por rota
    CONSTRAINT uq_rota_coleta UNIQUE (rota_id, coleta_id),
    -- Constraint: checkout deve ser posterior ao checkin
    CONSTRAINT chk_rota_coleta_checkout CHECK (
        checkout_em IS NULL OR checkin_em IS NULL OR checkout_em > checkin_em
    ),
    CONSTRAINT fk_rota_coleta_rota FOREIGN KEY (rota_id) REFERENCES rota(id) ON DELETE CASCADE,
    CONSTRAINT fk_rota_coleta_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Junction table Rota ↔ Coleta. Registra check-in/out com GPS e foto como evidência.';

-- -----------------------------------------
-- 2.10 RELATORIO_ESG
-- Relatório ESG gerado automaticamente por empresa/mês ou por usuário PF/mês.
-- Consolida métricas ambientais, sociais e de governança.
-- Para PJ: empresa_id preenchido, usuario_id opcional.
-- Para PF sem empresa: usuario_id preenchido, empresa_id nulo.
-- -----------------------------------------
CREATE TABLE relatorio_esg (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    empresa_id          INTEGER COMMENT 'FK para empresa. OPCIONAL — nulo quando o relatório é de PF sem vínculo empresarial.',
    usuario_id          INTEGER COMMENT 'FK para usuario. OPCIONAL — usado para PF que geram relatórios sem empresa vinculada.',
    mes                 INTEGER NOT NULL COMMENT '1 a 12',
    ano                 INTEGER NOT NULL,
    total_kg_coletado   DECIMAL(12, 2) NOT NULL DEFAULT 0,
    co2_evitado_kg      DECIMAL(12, 2) NOT NULL DEFAULT 0 COMMENT 'CO₂ evitado calculado com base no tipo de material reciclado.',
    distancia_total_km  DECIMAL(10, 2) NOT NULL DEFAULT 0,
    total_coletas       INTEGER NOT NULL DEFAULT 0,
    receita_total       DECIMAL(12, 2) NOT NULL DEFAULT 0,
    dados_detalhados    JSON COMMENT 'Breakdown por material, cooperado, etc.',
    gerado_em           DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em       DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: deve ter empresa_id OU usuario_id (pelo menos um)
    CONSTRAINT chk_relatorio_responsavel CHECK (empresa_id IS NOT NULL OR usuario_id IS NOT NULL),
    -- Constraint: um relatório por empresa/mês/ano (quando empresa_id preenchido)
    CONSTRAINT uq_relatorio_empresa_mes UNIQUE (empresa_id, mes, ano),
    -- Constraint: um relatório por usuario/mês/ano (quando usuario_id preenchido)
    CONSTRAINT uq_relatorio_usuario_mes UNIQUE (usuario_id, mes, ano),
    -- Constraint: mês válido
    CONSTRAINT chk_relatorio_mes CHECK (mes BETWEEN 1 AND 12),
    -- Constraint: ano razoável
    CONSTRAINT chk_relatorio_ano CHECK (ano BETWEEN 2020 AND 2100),
    CONSTRAINT fk_relatorio_empresa FOREIGN KEY (empresa_id) REFERENCES empresa(id) ON DELETE CASCADE,
    CONSTRAINT fk_relatorio_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Relatório ESG mensal. Para PJ: empresa_id preenchido. Para PF sem empresa: usuario_id preenchido.';

-- -----------------------------------------
-- 2.11 NOTIFICACAO
-- Alertas in-app enviados aos usuários.
-- -----------------------------------------
CREATE TABLE notificacao (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    usuario_id  INTEGER NOT NULL,
    tipo        ENUM('nova_coleta','coleta_agendada','coleta_em_transito','coleta_finalizada','coleta_cancelada','nova_negociacao','negociacao_aceita','negociacao_recusada','proposta_transporte','rota_atribuida','rota_concluida','mensagem_chat','alerta_sistema','lembrete') NOT NULL,
    titulo      VARCHAR(255) NOT NULL,
    mensagem    TEXT NOT NULL,
    dados       JSON COMMENT 'Dados extras: {coleta_id, rota_id, etc.}',
    lida        BOOLEAN NOT NULL DEFAULT FALSE,
    lida_em     DATETIME,
    criado_em   DATETIME NOT NULL DEFAULT NOW(),

    CONSTRAINT fk_notificacao_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Notificações in-app. Dados extras em JSON para deep linking.';

-- -----------------------------------------
-- 2.12 MENSAGEM
-- Chat entre partes vinculado a uma coleta.
-- -----------------------------------------
CREATE TABLE mensagem (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id     INTEGER NOT NULL,
    remetente_id  INTEGER NOT NULL,
    texto         TEXT NOT NULL,
    lida          BOOLEAN NOT NULL DEFAULT FALSE,
    lida_em       DATETIME,
    criado_em     DATETIME NOT NULL DEFAULT NOW(),

    CONSTRAINT fk_mensagem_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    CONSTRAINT fk_mensagem_remetente FOREIGN KEY (remetente_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Mensagens de chat entre partes, sempre vinculadas a uma coleta específica.';

-- -----------------------------------------
-- 2.13 AVALIACAO
-- Nota + comentário após finalização de uma coleta.
-- -----------------------------------------
CREATE TABLE avaliacao (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id     INTEGER NOT NULL,
    avaliador_id  INTEGER NOT NULL,
    avaliado_id   INTEGER NOT NULL,
    nota          INTEGER NOT NULL,
    comentario    TEXT,
    criado_em     DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: um avaliador por coleta
    CONSTRAINT uq_avaliacao_coleta_avaliador UNIQUE (coleta_id, avaliador_id),
    -- Constraint: nota entre 1 e 5
    CONSTRAINT chk_avaliacao_nota CHECK (nota BETWEEN 1 AND 5),
    -- Constraint: avaliador e avaliado devem ser diferentes
    CONSTRAINT chk_avaliacao_diferentes CHECK (avaliador_id != avaliado_id),
    CONSTRAINT fk_avaliacao_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    CONSTRAINT fk_avaliacao_avaliador FOREIGN KEY (avaliador_id) REFERENCES usuario(id) ON DELETE CASCADE,
    CONSTRAINT fk_avaliacao_avaliado FOREIGN KEY (avaliado_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Avaliação pós-coleta. Nota de 1 a 5 + comentário opcional.';

-- -----------------------------------------
-- 2.14 CONSENTIMENTO_LGPD
-- Registro de aceite de termos e políticas (LGPD compliance).
-- -----------------------------------------
CREATE TABLE consentimento_lgpd (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    usuario_id      INTEGER NOT NULL,
    tipo            ENUM('termos_uso','politica_privacidade','compartilhamento_dados','comunicacao_marketing','cookies') NOT NULL,
    versao          VARCHAR(20) NOT NULL COMMENT 'Versão do documento aceito. Permite rastrear qual versão o usuário aceitou.',
    aceito          BOOLEAN NOT NULL DEFAULT TRUE,
    ip_address      VARCHAR(45) COMMENT 'IPv4 ou IPv6',
    user_agent      TEXT,
    aceito_em       DATETIME NOT NULL DEFAULT NOW(),
    revogado_em     DATETIME,

    CONSTRAINT fk_consentimento_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Registro de consentimento LGPD. Cada aceite/revogação é um novo registro (auditável).';

-- -----------------------------------------
-- 2.15 LOG_AUDITORIA
-- Append-only: quem fez o quê, quando, de onde.
-- NUNCA deletar registros desta tabela.
-- -----------------------------------------
CREATE TABLE log_auditoria (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    usuario_id    INTEGER COMMENT 'NULL para ações do sistema',
    acao          ENUM('criar','atualizar','deletar','login','logout','exportar','agendar','cancelar','aprovar','recusar') NOT NULL,
    entidade      VARCHAR(100) NOT NULL COMMENT 'Nome da tabela afetada',
    entidade_id   INTEGER COMMENT 'ID do registro afetado',
    dados_antes   JSON COMMENT 'Snapshot JSON do registro ANTES da alteração (para rollback/auditoria)',
    dados_depois  JSON COMMENT 'Snapshot JSON do registro DEPOIS da alteração',
    ip_address    VARCHAR(45),
    user_agent    TEXT,
    criado_em     DATETIME NOT NULL DEFAULT NOW(),

    CONSTRAINT fk_log_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Log de auditoria append-only. NUNCA deletar registros. Registra todas as ações do sistema.';

-- -----------------------------------------
-- 2.16 SESSAO
-- Controle de sessões ativas com expiração de 8 horas.
-- -----------------------------------------
CREATE TABLE sessao (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    usuario_id          INTEGER NOT NULL,
    token_hash          VARCHAR(255) NOT NULL UNIQUE COMMENT 'Hash SHA-256 do JWT',
    refresh_token_hash  VARCHAR(255) UNIQUE COMMENT 'Hash do refresh token',
    ip_address          VARCHAR(45),
    user_agent          TEXT,
    expira_em           DATETIME NOT NULL COMMENT 'criado_em + 8h',
    revogada            BOOLEAN NOT NULL DEFAULT FALSE,
    revogada_em         DATETIME,
    criado_em           DATETIME NOT NULL DEFAULT NOW(),
    atualizado_em       DATETIME NOT NULL DEFAULT NOW(),

    -- Constraint: expiração deve ser futura em relação à criação
    CONSTRAINT chk_sessao_expiracao CHECK (expira_em > criado_em),
    CONSTRAINT fk_sessao_usuario FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Sessões ativas. Expiram automaticamente após 8 horas (RNF08).';


-- =============================================
-- 3. INDEXES
-- =============================================

-- --- EMPRESA ---
CREATE INDEX idx_empresa_tipo ON empresa(tipo);
CREATE INDEX idx_empresa_cnpj ON empresa(cnpj);
CREATE INDEX idx_empresa_ativo ON empresa(ativo);
-- Spatial index para busca por região
ALTER TABLE empresa ADD SPATIAL INDEX idx_empresa_localizacao (localizacao);

-- --- USUARIO ---
CREATE INDEX idx_usuario_empresa_id ON usuario(empresa_id);
CREATE INDEX idx_usuario_email ON usuario(email);
CREATE INDEX idx_usuario_ativo ON usuario(ativo);
-- Note: MySQL doesn't have GIN indexes for JSON arrays.
-- Use JSON_CONTAINS(roles, '"gerador"') in queries instead of @> operator.
-- A functional index on JSON is not practical here; rely on full table scan or
-- add a generated column if performance requires it.
-- Spatial index para busca por proximidade
ALTER TABLE usuario ADD SPATIAL INDEX idx_usuario_localizacao (localizacao);

-- --- COLETA ---
-- Index composto: queries frequentes por gerador + status
CREATE INDEX idx_coleta_gerador_status ON coleta(gerador_id, status);
CREATE INDEX idx_coleta_comprador ON coleta(comprador_id);
CREATE INDEX idx_coleta_status ON coleta(status);
CREATE INDEX idx_coleta_criado_em ON coleta(criado_em);
-- Index composto: busca por status + região (lat/lng)
CREATE INDEX idx_coleta_status_regiao ON coleta(status, lat_origem, lng_origem);
-- Spatial indexes para queries geográficas (ex: coletas num raio de 10km)
ALTER TABLE coleta ADD SPATIAL INDEX idx_coleta_localizacao_origem (localizacao_origem);
ALTER TABLE coleta ADD SPATIAL INDEX idx_coleta_localizacao_destino (localizacao_destino);
-- Index para coletas ativas (MySQL doesn't support partial indexes — regular index)
CREATE INDEX idx_coleta_ativas ON coleta(status, criado_em);

-- --- MATERIAL ---
CREATE INDEX idx_material_coleta ON material(coleta_id);
CREATE INDEX idx_material_categoria ON material(categoria);

-- --- DISPONIBILIDADE ---
CREATE INDEX idx_disponibilidade_coleta_dia ON disponibilidade(coleta_id, dia);
-- Index para limpeza de reservas expiradas (job periódico)
-- MySQL doesn't support partial indexes — regular index
CREATE INDEX idx_disponibilidade_reserva_expiracao ON disponibilidade(reservado, reservado_em);

-- --- NEGOCIACAO ---
CREATE INDEX idx_negociacao_coleta_status ON negociacao(coleta_id, status);
CREATE INDEX idx_negociacao_proponente ON negociacao(proponente_id);
-- Index para job de expiração automática (48h)
-- MySQL doesn't support partial indexes — regular index
CREATE INDEX idx_negociacao_expiracao ON negociacao(expira_em);

-- --- PROPOSTA_TRANSPORTE ---
CREATE INDEX idx_proposta_transporte_coleta ON proposta_transporte(coleta_id);
CREATE INDEX idx_proposta_transporte_transportadora ON proposta_transporte(transportadora_id);
CREATE INDEX idx_proposta_transporte_status ON proposta_transporte(status);

-- --- ROTA ---
CREATE INDEX idx_rota_cooperado_data ON rota(cooperado_id, data_rota);
CREATE INDEX idx_rota_coordenador ON rota(coordenador_id);
CREATE INDEX idx_rota_status ON rota(status);
CREATE INDEX idx_rota_data ON rota(data_rota);

-- --- ROTA_COLETA ---
CREATE INDEX idx_rota_coleta_rota_ordem ON rota_coleta(rota_id, ordem);

-- --- RELATORIO_ESG ---
CREATE INDEX idx_relatorio_empresa ON relatorio_esg(empresa_id);
CREATE INDEX idx_relatorio_usuario ON relatorio_esg(usuario_id);
CREATE INDEX idx_relatorio_periodo ON relatorio_esg(ano, mes);

-- --- NOTIFICACAO ---
-- Index composto: notificações não lidas por usuário (query mais frequente)
CREATE INDEX idx_notificacao_usuario_lida ON notificacao(usuario_id, lida);
CREATE INDEX idx_notificacao_usuario_criado ON notificacao(usuario_id, criado_em);

-- --- MENSAGEM ---
-- Index composto: mensagens por coleta ordenadas por data
CREATE INDEX idx_mensagem_coleta_criado ON mensagem(coleta_id, criado_em);
CREATE INDEX idx_mensagem_remetente ON mensagem(remetente_id);

-- --- AVALIACAO ---
CREATE INDEX idx_avaliacao_avaliado ON avaliacao(avaliado_id);

-- --- CONSENTIMENTO_LGPD ---
CREATE INDEX idx_consentimento_usuario_tipo ON consentimento_lgpd(usuario_id, tipo);

-- --- LOG_AUDITORIA ---
CREATE INDEX idx_log_usuario ON log_auditoria(usuario_id);
CREATE INDEX idx_log_entidade ON log_auditoria(entidade, entidade_id);
CREATE INDEX idx_log_acao ON log_auditoria(acao);
CREATE INDEX idx_log_criado_em ON log_auditoria(criado_em);
-- Index composto para queries de auditoria: "o que aconteceu com a coleta 42?"
CREATE INDEX idx_log_entidade_periodo ON log_auditoria(entidade, entidade_id, criado_em);

-- --- SESSAO ---
CREATE INDEX idx_sessao_usuario ON sessao(usuario_id);
CREATE INDEX idx_sessao_expiracao ON sessao(expira_em);
CREATE INDEX idx_sessao_token ON sessao(token_hash);


-- =============================================
-- 4. TRIGGERS E STORED PROCEDURES
-- =============================================

DELIMITER //

-- -----------------------------------------
-- 4.1 Triggers: atualizar campo atualizado_em automaticamente
-- MySQL requires separate triggers per table (no reusable trigger functions)
-- -----------------------------------------

CREATE TRIGGER trg_empresa_atualizado_em
    BEFORE UPDATE ON empresa
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_usuario_atualizado_em
    BEFORE UPDATE ON usuario
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_coleta_atualizado_em
    BEFORE UPDATE ON coleta
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_material_atualizado_em
    BEFORE UPDATE ON material
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_disponibilidade_atualizado_em
    BEFORE UPDATE ON disponibilidade
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_negociacao_atualizado_em
    BEFORE UPDATE ON negociacao
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_proposta_transporte_atualizado_em
    BEFORE UPDATE ON proposta_transporte
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_rota_atualizado_em
    BEFORE UPDATE ON rota
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_rota_coleta_atualizado_em
    BEFORE UPDATE ON rota_coleta
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_relatorio_esg_atualizado_em
    BEFORE UPDATE ON relatorio_esg
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

CREATE TRIGGER trg_sessao_atualizado_em
    BEFORE UPDATE ON sessao
    FOR EACH ROW
BEGIN
    SET NEW.atualizado_em = NOW();
END//

-- -----------------------------------------
-- 4.2 Triggers: sincronizar campo geometry a partir de lat/lng
-- Mantém o campo localizacao sincronizado com latitude/longitude.
-- MySQL needs separate INSERT and UPDATE triggers per table.
-- -----------------------------------------

-- EMPRESA: INSERT
CREATE TRIGGER trg_empresa_localizacao_insert
    BEFORE INSERT ON empresa
    FOR EACH ROW
BEGIN
    IF NEW.latitude IS NOT NULL AND NEW.longitude IS NOT NULL THEN
        SET NEW.localizacao = ST_GeomFromText(CONCAT('POINT(', NEW.longitude, ' ', NEW.latitude, ')'), 4326);
    ELSE
        SET NEW.localizacao = NULL;
    END IF;
END//

-- EMPRESA: UPDATE
CREATE TRIGGER trg_empresa_localizacao_update
    BEFORE UPDATE ON empresa
    FOR EACH ROW
    FOLLOWS trg_empresa_atualizado_em
BEGIN
    IF NEW.latitude IS NOT NULL AND NEW.longitude IS NOT NULL THEN
        SET NEW.localizacao = ST_GeomFromText(CONCAT('POINT(', NEW.longitude, ' ', NEW.latitude, ')'), 4326);
    ELSE
        SET NEW.localizacao = NULL;
    END IF;
END//

-- USUARIO: INSERT
CREATE TRIGGER trg_usuario_localizacao_insert
    BEFORE INSERT ON usuario
    FOR EACH ROW
BEGIN
    IF NEW.latitude IS NOT NULL AND NEW.longitude IS NOT NULL THEN
        SET NEW.localizacao = ST_GeomFromText(CONCAT('POINT(', NEW.longitude, ' ', NEW.latitude, ')'), 4326);
    ELSE
        SET NEW.localizacao = NULL;
    END IF;
END//

-- USUARIO: UPDATE
CREATE TRIGGER trg_usuario_localizacao_update
    BEFORE UPDATE ON usuario
    FOR EACH ROW
    FOLLOWS trg_usuario_atualizado_em
BEGIN
    IF NEW.latitude IS NOT NULL AND NEW.longitude IS NOT NULL THEN
        SET NEW.localizacao = ST_GeomFromText(CONCAT('POINT(', NEW.longitude, ' ', NEW.latitude, ')'), 4326);
    ELSE
        SET NEW.localizacao = NULL;
    END IF;
END//

-- COLETA: INSERT
CREATE TRIGGER trg_coleta_localizacao_insert
    BEFORE INSERT ON coleta
    FOR EACH ROW
BEGIN
    -- Origem
    IF NEW.lat_origem IS NOT NULL AND NEW.lng_origem IS NOT NULL THEN
        SET NEW.localizacao_origem = ST_GeomFromText(CONCAT('POINT(', NEW.lng_origem, ' ', NEW.lat_origem, ')'), 4326);
    ELSE
        SET NEW.localizacao_origem = NULL;
    END IF;
    -- Destino
    IF NEW.lat_destino IS NOT NULL AND NEW.lng_destino IS NOT NULL THEN
        SET NEW.localizacao_destino = ST_GeomFromText(CONCAT('POINT(', NEW.lng_destino, ' ', NEW.lat_destino, ')'), 4326);
    ELSE
        SET NEW.localizacao_destino = NULL;
    END IF;
END//

-- COLETA: UPDATE
CREATE TRIGGER trg_coleta_localizacao_update
    BEFORE UPDATE ON coleta
    FOR EACH ROW
    FOLLOWS trg_coleta_atualizado_em
BEGIN
    -- Origem
    IF NEW.lat_origem IS NOT NULL AND NEW.lng_origem IS NOT NULL THEN
        SET NEW.localizacao_origem = ST_GeomFromText(CONCAT('POINT(', NEW.lng_origem, ' ', NEW.lat_origem, ')'), 4326);
    ELSE
        SET NEW.localizacao_origem = NULL;
    END IF;
    -- Destino
    IF NEW.lat_destino IS NOT NULL AND NEW.lng_destino IS NOT NULL THEN
        SET NEW.localizacao_destino = ST_GeomFromText(CONCAT('POINT(', NEW.lng_destino, ' ', NEW.lat_destino, ')'), 4326);
    ELSE
        SET NEW.localizacao_destino = NULL;
    END IF;
END//

-- -----------------------------------------
-- 4.3 Trigger: impedir DELETE em log_auditoria (append-only)
-- -----------------------------------------
CREATE TRIGGER trg_log_auditoria_no_delete
    BEFORE DELETE ON log_auditoria
    FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Não é permitido deletar registros da tabela log_auditoria. Esta tabela é append-only.';
END//

-- -----------------------------------------
-- 4.4 Trigger: impedir UPDATE em log_auditoria (imutável)
-- -----------------------------------------
CREATE TRIGGER trg_log_auditoria_no_update
    BEFORE UPDATE ON log_auditoria
    FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Não é permitido alterar registros da tabela log_auditoria. Esta tabela é imutável.';
END//

-- -----------------------------------------
-- 4.5 Stored Procedure: expirar negociações pendentes após 48h
-- Deve ser chamada por um job periódico (MySQL Event Scheduler ou Bull queue).
-- -----------------------------------------
CREATE PROCEDURE sp_expirar_negociacoes(OUT total_expiradas INT)
BEGIN
    UPDATE negociacao
    SET status = 'expirada',
        atualizado_em = NOW()
    WHERE status = 'pendente'
      AND expira_em < NOW();

    SET total_expiradas = ROW_COUNT();

    -- Registra no log
    IF total_expiradas > 0 THEN
        INSERT INTO log_auditoria (usuario_id, acao, entidade, entidade_id, dados_depois, criado_em)
        VALUES (NULL, 'atualizar', 'negociacao', NULL,
                JSON_OBJECT('acao', 'expiracao_automatica', 'total', total_expiradas),
                NOW());
    END IF;
END//

-- -----------------------------------------
-- 4.6 Stored Procedure: liberar slots de disponibilidade com reserva expirada (10 min)
-- -----------------------------------------
CREATE PROCEDURE sp_liberar_slots_expirados(OUT total_liberados INT)
BEGIN
    UPDATE disponibilidade
    SET reservado = FALSE,
        reservado_por = NULL,
        reservado_em = NULL,
        atualizado_em = NOW()
    WHERE reservado = TRUE
      AND confirmado = FALSE
      AND reservado_em < NOW() - INTERVAL 10 MINUTE;

    SET total_liberados = ROW_COUNT();
END//

-- -----------------------------------------
-- 4.7 Stored Procedure: limpar sessões expiradas
-- -----------------------------------------
CREATE PROCEDURE sp_limpar_sessoes_expiradas(OUT total_limpas INT)
BEGIN
    UPDATE sessao
    SET revogada = TRUE,
        revogada_em = NOW(),
        atualizado_em = NOW()
    WHERE revogada = FALSE
      AND expira_em < NOW();

    SET total_limpas = ROW_COUNT();
END//

DELIMITER ;


-- =============================================
-- 5. VIEWS ÚTEIS
-- =============================================

-- -----------------------------------------
-- 5.1 View: coletas disponíveis com dados do gerador e materiais
-- Note: MySQL doesn't have ARRAY_AGG or FILTER. Using GROUP_CONCAT instead.
-- -----------------------------------------
CREATE OR REPLACE VIEW vw_coletas_disponiveis AS
SELECT
    c.id AS coleta_id,
    c.status,
    c.modelo_preco,
    c.preco_sugerido,
    c.endereco_origem,
    c.lat_origem,
    c.lng_origem,
    c.quantidade_estimada,
    c.observacoes,
    c.criado_em,
    u.id AS gerador_id,
    u.nome_completo AS gerador_nome,
    u.email AS gerador_email,
    e.razao_social AS empresa_nome,
    e.tipo AS empresa_tipo,
    GROUP_CONCAT(DISTINCT m.descricao SEPARATOR ', ') AS materiais
FROM coleta c
JOIN usuario u ON c.gerador_id = u.id
LEFT JOIN empresa e ON u.empresa_id = e.id
LEFT JOIN material m ON m.coleta_id = c.id
WHERE c.ativo = TRUE
  AND c.status = 'disponivel'
GROUP BY c.id, c.status, c.modelo_preco, c.preco_sugerido, c.endereco_origem,
         c.lat_origem, c.lng_origem, c.quantidade_estimada, c.observacoes, c.criado_em,
         u.id, u.nome_completo, u.email, e.razao_social, e.tipo;

-- -----------------------------------------
-- 5.2 View: dashboard de métricas por empresa
-- Inclui coletas de todos os usuários vinculados à empresa.
-- Para PF sem empresa, usar vw_dashboard_usuario.
-- Note: MySQL doesn't have COUNT() FILTER. Using SUM(CASE WHEN ...) instead.
-- -----------------------------------------
CREATE OR REPLACE VIEW vw_dashboard_empresa AS
SELECT
    e.id AS empresa_id,
    e.razao_social,
    e.tipo,
    SUM(CASE WHEN c.status = 'finalizada' THEN 1 ELSE 0 END) AS coletas_finalizadas,
    SUM(CASE WHEN c.status = 'disponivel' THEN 1 ELSE 0 END) AS coletas_disponiveis,
    SUM(CASE WHEN c.status = 'agendada' THEN 1 ELSE 0 END) AS coletas_agendadas,
    COALESCE(SUM(r.total_kg_coletado), 0) AS total_kg_coletado,
    COALESCE(SUM(r.co2_evitado_kg), 0) AS total_co2_evitado
FROM empresa e
LEFT JOIN usuario u ON u.empresa_id = e.id
LEFT JOIN coleta c ON c.gerador_id = u.id AND c.ativo = TRUE
LEFT JOIN relatorio_esg r ON r.empresa_id = e.id
WHERE e.ativo = TRUE
GROUP BY e.id, e.razao_social, e.tipo;

-- -----------------------------------------
-- 5.3 View: dashboard de métricas por usuário (PF sem empresa)
-- Permite que pessoas físicas sem vínculo empresarial vejam suas métricas.
-- Suporta modelos B2C e C2C.
-- Note: MySQL doesn't have COUNT() FILTER. Using SUM(CASE WHEN ...) instead.
-- -----------------------------------------
CREATE OR REPLACE VIEW vw_dashboard_usuario AS
SELECT
    u.id AS usuario_id,
    u.nome_completo,
    u.email,
    u.empresa_id,
    CASE WHEN u.empresa_id IS NULL THEN 'Pessoa Física' ELSE 'Vinculado a empresa' END AS tipo_usuario,
    SUM(CASE WHEN cg.status = 'finalizada' THEN 1 ELSE 0 END) AS coletas_geradas_finalizadas,
    SUM(CASE WHEN cg.status = 'disponivel' THEN 1 ELSE 0 END) AS coletas_geradas_disponiveis,
    SUM(CASE WHEN cc.status = 'finalizada' THEN 1 ELSE 0 END) AS coletas_compradas_finalizadas,
    COALESCE(SUM(r.total_kg_coletado), 0) AS total_kg_coletado,
    COALESCE(SUM(r.co2_evitado_kg), 0) AS total_co2_evitado,
    COALESCE(SUM(r.receita_total), 0) AS receita_total
FROM usuario u
LEFT JOIN coleta cg ON cg.gerador_id = u.id AND cg.ativo = TRUE
LEFT JOIN coleta cc ON cc.comprador_id = u.id AND cc.ativo = TRUE
LEFT JOIN relatorio_esg r ON r.usuario_id = u.id
WHERE u.ativo = TRUE
GROUP BY u.id, u.nome_completo, u.email, u.empresa_id;


-- =============================================
-- 6. SEED DATA — Dados do mockDatabase do protótipo
-- Corresponde aos 8 usuários, 6 empresas e 8 coletas do index.html
--
-- NOTA: Modelos de negócio representados no seed:
--   - Usuários 1 (Carlos): PJ vinculado à empresa 1 (B2B)
--   - Usuários 2-3 (Fernanda, Joana): PJ vinculados à cooperativa 2
--   - Usuário 4 (Ana): PF sem empresa (B2C/C2C) — empresa_id = NULL
--   - Usuários 5-8: PF sem empresa — empresa_id = NULL
-- =============================================

-- -----------------------------------------
-- 6.1 Empresas (6 empresas do mockDatabase.companies)
-- -----------------------------------------
INSERT INTO empresa (id, razao_social, cnpj, tipo) VALUES
    (1, 'Empresa Geradora Exemplo',       '11.111.111/0001-11', 'geradora'),
    (2, 'Cooperativa Rota Verde',          '22.222.222/0001-22', 'cooperativa'),
    (3, 'Oficina Mecânica Pistão',         '33.333.333/0001-33', 'geradora'),
    (4, 'Restaurante Sabor Mineiro',       '44.444.444/0001-44', 'geradora'),
    (5, 'Condomínio Residencial Flores',   '55.555.555/0001-55', 'geradora'),
    (6, 'Gráfica Impressão Rápida',        '66.666.666/0001-66', 'geradora');

-- -----------------------------------------
-- 6.2 Usuários (8 usuários do mockDatabase.users)
-- Senhas: hash bcrypt de 'Senha@123' (gerado com cost 10)
-- Em produção, usar bcrypt real. Aqui usamos placeholder.
-- -----------------------------------------
INSERT INTO usuario (id, empresa_id, nome_completo, email, senha_hash, cpf, cnpj, endereco, cep, numero, latitude, longitude, roles, sobre, fundada_em, no_app_desde, certificados, documentos) VALUES
    -- 1. Carlos (Empresa Geradora) — role: gerador (empresa)
    (1, 1, 'Carlos (Empresa)', 'carlos@empresa.com',
     '$2b$10$placeholder_hash_carlos_senha123',
     NULL, '11.111.111/0001-11',
     'Rua da Empresa, 1, Centro', '11111-111', '100',
     -19.9208, -43.9351,
     '["gerador"]',
     'Empresa geradora de resíduos industriais com foco em sustentabilidade e economia circular.',
     '2010-03-15', '2024-06-01',
     '["ISO 14001:2015 - Gestão Ambiental", "Licença Ambiental COPAM MG"]',
     '[{"nome": "Alvará de Funcionamento 2025", "tipo": "pdf", "url": "https://example.com/doc1.pdf"},
       {"nome": "Licença Ambiental COPAM", "tipo": "pdf", "url": "https://example.com/doc2.pdf"},
       {"nome": "Contrato Social", "tipo": "pdf", "url": "https://example.com/doc3.pdf"}]'),

    -- 2. Fernanda (Coordenadora da Cooperativa)
    (2, 2, 'Fernanda (Coordenadora)', 'fernanda@coop.com',
     '$2b$10$placeholder_hash_fernanda_senha123',
     '222.222.222-22', NULL,
     'Rua da Coop, 2, Savassi', '22222-222', '200',
     -19.9328, -43.9351,
     '["coordenador"]',
     NULL, NULL, '2024-06-01', '[]', NULL),

    -- 3. Joana (Cooperado da Cooperativa)
    (3, 2, 'Joana (Cooperado)', 'joana@coop.com',
     '$2b$10$placeholder_hash_joana_senha123',
     '333.333.333-33', NULL,
     'Rua da Joana, 3, Buritis', '33333-333', '300',
     -19.9744, -43.9654,
     '["cooperado"]',
     NULL, NULL, '2024-06-01', '[]', NULL),

    -- 4. Ana (Pessoa Física — geradora)
    (4, NULL, 'Ana (Pessoa Física)', 'ana@pessoa.com',
     '$2b$10$placeholder_hash_ana_senha123',
     '444.444.444-44', NULL,
     'Avenida do Contorno, 5000, Funcionários', '44444-444', '5000',
     -19.9310, -43.9340,
     '["gerador"]',
     'Moradora consciente que separa resíduos recicláveis para coleta.',
     NULL, '2025-01-10', '[]',
     '[{"nome": "Comprovante de Residência", "tipo": "pdf", "url": "https://example.com/doc4.pdf"}]'),

    -- 5. Sr. Roberto (Pessoa Física — gerador, Oficina Pistão)
    (5, NULL, 'Sr. Roberto', 'roberto@pistao.com',
     '$2b$10$placeholder_hash_roberto_senha123',
     '111.222.333-44', NULL,
     'Rua das Oficinas, 45, Bairro Amazonas', '30000-001', '45',
     -19.9488, -43.9872,
     '["gerador"]',
     'Oficina mecânica especializada em veículos pesados. Gera resíduos metálicos e óleo usado regularmente.',
     '2005-08-20', '2024-11-05',
     '["Cadastro Técnico Federal IBAMA", "Certificado de Destinação de Óleo Usado"]',
     '[{"nome": "Alvará de Funcionamento", "tipo": "pdf", "url": "https://example.com/doc5.pdf"},
       {"nome": "Certificado IBAMA", "tipo": "pdf", "url": "https://example.com/doc6.pdf"},
       {"nome": "Plano de Gerenciamento de Resíduos", "tipo": "pdf", "url": "https://example.com/doc7.pdf"}]'),

    -- 6. Mariana (Pessoa Física — geradora, Restaurante)
    (6, NULL, 'Mariana (Gerente)', 'mariana@sabor.com',
     '$2b$10$placeholder_hash_mariana_senha123',
     '222.333.444-55', NULL,
     'Av. Afonso Pena, 2300, Funcionários', '30000-002', '2300',
     -19.9299, -43.9328,
     '["gerador"]',
     'Restaurante de culinária mineira com compromisso ambiental. Separa vidros e orgânicos.',
     '2012-05-10', '2024-09-15',
     '["Selo Verde BH", "Alvará Sanitário VISA"]',
     '[{"nome": "Alvará Sanitário", "tipo": "pdf", "url": "https://example.com/doc8.pdf"},
       {"nome": "Certificado Selo Verde", "tipo": "pdf", "url": "https://example.com/doc9.pdf"}]'),

    -- 7. Síndico Marcos (Pessoa Física — gerador, Condomínio)
    (7, NULL, 'Síndico Marcos', 'marcos@flores.com',
     '$2b$10$placeholder_hash_marcos_senha123',
     '333.444.555-66', NULL,
     'Rua dos Jardins, 700, Buritis', '30000-003', '700',
     -19.9744, -43.9654,
     '["gerador"]',
     'Condomínio residencial com 120 unidades. Programa de coleta seletiva ativo desde 2023.',
     '2018-02-01', '2024-08-20',
     '["Programa Lixo Zero BH"]',
     '[{"nome": "Ata de Assembleia - Coleta Seletiva", "tipo": "pdf", "url": "https://example.com/doc10.pdf"},
       {"nome": "Convenção do Condomínio", "tipo": "pdf", "url": "https://example.com/doc11.pdf"}]'),

    -- 8. Beatriz (Pessoa Física — geradora, Gráfica)
    (8, NULL, 'Beatriz', 'beatriz@grafica.com',
     '$2b$10$placeholder_hash_beatriz_senha123',
     '444.555.666-77', NULL,
     'Rua Ceará, 150, Santa Efigênia', '30000-004', '150',
     -19.9213, -43.9248,
     '["gerador"]',
     'Gráfica de médio porte especializada em impressão offset. Gera grande volume de aparas de papel.',
     '2000-11-30', '2024-07-12',
     '["FSC - Cadeia de Custódia", "ISO 9001:2015"]',
     '[{"nome": "Certificado FSC", "tipo": "pdf", "url": "https://example.com/doc12.pdf"},
       {"nome": "Relatório Anual de Resíduos 2024", "tipo": "pdf", "url": "https://example.com/doc13.pdf"},
       {"nome": "Manual de Boas Práticas Ambientais", "tipo": "pdf", "url": "https://example.com/doc14.pdf"}]');

-- -----------------------------------------
-- 6.3 Coletas (8 coletas do mockDatabase.collections)
-- -----------------------------------------
INSERT INTO coleta (id, gerador_id, comprador_id, status, endereco_origem, lat_origem, lng_origem, observacoes, quantidade_estimada, agendada_para, finalizada_em) VALUES
    -- Coleta 1: Carlos/Empresa — Pendente (= disponivel)
    (1, 1, NULL, 'disponivel',
     'Av. Industrial, 100, Contagem', -19.9245, -43.9352,
     'Material em caçambas. Acesso fácil para camiões.', 'Aprox. 150kg',
     NULL, NULL),

    -- Coleta 2: Carlos/Empresa — Agendada
    (2, 1, NULL, 'agendada',
     'Rua do Comércio, 500, Centro', -19.9523, -43.9433,
     'Recolha nos fundos.', 'Aprox. 80kg',
     '2025-10-10 09:00:00', NULL),

    -- Coleta 3: Carlos/Empresa — Finalizada (Recolhida)
    (3, 1, NULL, 'finalizada',
     'Av. Principal, 123, Savassi', -19.9190, -43.9386,
     'Recolha na portaria.', 'Aprox. 30kg',
     '2025-09-15 10:00:00', '2025-09-15 14:00:00'),

    -- Coleta 4: Sr. Roberto/Oficina Pistão — Disponível
    (4, 5, NULL, 'disponivel',
     'Rua das Oficinas, 45, Bairro Amazonas', -19.9488, -43.9872,
     'Tambores de óleo. Coletar apenas os tambores azuis.', '10 Tambores',
     NULL, NULL),

    -- Coleta 5: Mariana/Restaurante — Disponível
    (5, 6, NULL, 'disponivel',
     'Av. Afonso Pena, 2300, Funcionários', -19.9299, -43.9328,
     'Vidros de restaurante. Coleta nos fundos, Cuidado: material frágil.', 'Aprox. 50kg',
     NULL, NULL),

    -- Coleta 6: Síndico Marcos/Condomínio — Disponível
    (6, 7, NULL, 'disponivel',
     'Rua dos Jardins, 700, Buritis', -19.9744, -43.9654,
     'Coleta seletiva condomínio. Coleta na guarita principal, às terças.', 'Aprox. 200kg',
     NULL, NULL),

    -- Coleta 7: Beatriz/Gráfica — Disponível
    (7, 8, NULL, 'disponivel',
     'Rua Ceará, 150, Santa Efigênia', -19.9213, -43.9248,
     'Aparas de papel. Material enfardado. Acesso pela doca.', 'Aprox. 120kg',
     NULL, NULL),

    -- Coleta 8: Ana (Pessoa Física) — Disponível
    (8, 4, NULL, 'disponivel',
     'Avenida do Contorno, 5000, Funcionários', -19.9310, -43.9340,
     'Garrafas PET e caixas. Deixar na portaria do prédio.', 'Aprox. 5kg',
     NULL, NULL);

-- -----------------------------------------
-- 6.4 Materiais (vinculados às coletas do seed)
-- -----------------------------------------
INSERT INTO material (coleta_id, categoria, descricao, quantidade_estimada_kg, preco_por_kg) VALUES
    -- Coleta 1: Metal (Aço) + Papelão
    (1, 'metal',   'Metal (Aço)',              100.00, 1.50),
    (1, 'papelao', 'Papelão',                   50.00, 0.40),
    -- Coleta 2: Papelão (caixas)
    (2, 'papelao', 'Papelão (caixas)',           80.00, 0.40),
    -- Coleta 3: Papel Branco
    (3, 'papel',   'Papel Branco',               30.00, 0.80),
    -- Coleta 4: Metal (Latas) + Óleo usado
    (4, 'metal',   'Metal (Latas)',              NULL,  2.00),
    (4, 'oleo',    'Óleo usado',                NULL,  0.50),
    -- Coleta 5: Vidro (Garrafas)
    (5, 'vidro',   'Vidro (Garrafas)',           50.00, 0.25),
    -- Coleta 6: Plástico (PET) + Papelão + Vidro
    (6, 'plastico','Plástico (PET)',             80.00, 1.20),
    (6, 'papelao', 'Papelão',                   70.00, 0.40),
    (6, 'vidro',   'Vidro',                      50.00, 0.25),
    -- Coleta 7: Papel Branco (Aparas)
    (7, 'papel',   'Papel Branco (Aparas)',     120.00, 0.80),
    -- Coleta 8: Plástico (PET) + Papelão
    (8, 'plastico','Plástico (PET)',              3.00, 1.20),
    (8, 'papelao', 'Papelão',                    2.00, 0.40);

-- -----------------------------------------
-- 6.5 Notificações (do mockDatabase.notifications)
-- -----------------------------------------
INSERT INTO notificacao (usuario_id, tipo, titulo, mensagem, lida, criado_em) VALUES
    -- Notificações para coordenadora Fernanda (id=2)
    (2, 'nova_coleta',     'Nova coleta pendente',    'Nova coleta pendente: Oficina Pistão',                  FALSE, NOW() - INTERVAL 15 MINUTE),
    (2, 'rota_concluida',  'Rota finalizada',         'Joana (Cooperado) finalizou a rota #124',               FALSE, NOW() - INTERVAL 3 HOUR),
    (2, 'alerta_sistema',  'Manutenção agendada',     'Manutenção agendada para 22/10 às 23:00',               TRUE,  NOW() - INTERVAL 1 DAY),
    (2, 'nova_coleta',     'Nova coleta pendente',    'Nova coleta pendente: Condomínio Flores',               TRUE,  NOW() - INTERVAL 2 DAY),
    (2, 'nova_coleta',     'Nova coleta pendente',    'Nova coleta pendente: Ana (Pessoa Física)',             TRUE,  NOW() - INTERVAL 3 DAY);

-- -----------------------------------------
-- 6.6 Mensagens (do mockDatabase.messages)
-- -----------------------------------------
INSERT INTO mensagem (coleta_id, remetente_id, texto, lida, criado_em) VALUES
    -- Chat da coleta 2 (agendada)
    (2, 1, 'Sua coleta foi aprovada! Nossa equipe chegará em breve.', TRUE,  '2025-10-09 10:00:00'),
    (2, 4, 'Perfeito, obrigado!',                                     TRUE,  '2025-10-09 10:05:00');

-- -----------------------------------------
-- 6.7 Disponibilidades de exemplo (slots para coletas disponíveis)
-- -----------------------------------------
INSERT INTO disponibilidade (coleta_id, dia, hora_inicio, hora_fim) VALUES
    -- Coleta 1: slots de exemplo
    (1, CURDATE() + INTERVAL 3 DAY,  '08:00', '10:00'),
    (1, CURDATE() + INTERVAL 3 DAY,  '14:00', '16:00'),
    (1, CURDATE() + INTERVAL 5 DAY,  '09:00', '11:00'),
    -- Coleta 4: slots para Oficina Pistão
    (4, CURDATE() + INTERVAL 2 DAY,  '08:00', '12:00'),
    (4, CURDATE() + INTERVAL 4 DAY,  '13:00', '17:00'),
    -- Coleta 6: slots para Condomínio (terças)
    (6, CURDATE() + INTERVAL 7 DAY,  '08:00', '10:00'),
    (6, CURDATE() + INTERVAL 7 DAY,  '10:00', '12:00'),
    -- Coleta 8: slots para Ana (PF)
    (8, CURDATE() + INTERVAL 1 DAY,  '09:00', '11:00'),
    (8, CURDATE() + INTERVAL 2 DAY,  '14:00', '16:00');

-- -----------------------------------------
-- 6.8 Consentimentos LGPD iniciais (todos os usuários aceitaram termos)
-- -----------------------------------------
INSERT INTO consentimento_lgpd (usuario_id, tipo, versao, aceito, aceito_em)
SELECT id, 'termos_uso', '1.0', TRUE, criado_em
FROM usuario;

INSERT INTO consentimento_lgpd (usuario_id, tipo, versao, aceito, aceito_em)
SELECT id, 'politica_privacidade', '1.0', TRUE, criado_em
FROM usuario;


-- =============================================
-- Re-enable foreign key checks
-- =============================================
SET FOREIGN_KEY_CHECKS = 1;


-- =============================================
-- 7. QUERIES ÚTEIS DE EXEMPLO
-- =============================================

-- Exemplo 1: Buscar coletas disponíveis num raio de 5km de um ponto
-- SELECT c.*,
--     ST_Distance_Sphere(
--         c.localizacao_origem,
--         ST_GeomFromText(CONCAT('POINT(', -43.9351, ' ', -19.9208, ')'), 4326)
--     ) AS distancia_metros
-- FROM coleta c
-- WHERE c.status = 'disponivel'
--   AND c.ativo = TRUE
--   AND ST_Distance_Sphere(
--         c.localizacao_origem,
--         ST_GeomFromText(CONCAT('POINT(', -43.9351, ' ', -19.9208, ')'), 4326)
--     ) <= 5000  -- 5km em metros
-- ORDER BY distancia_metros;

-- Exemplo 2: Relatório ESG consolidado de uma empresa
-- SELECT
--     e.razao_social,
--     SUM(r.total_kg_coletado) AS total_kg,
--     SUM(r.co2_evitado_kg) AS total_co2_evitado,
--     SUM(r.total_coletas) AS total_coletas,
--     SUM(r.receita_total) AS receita_total
-- FROM relatorio_esg r
-- JOIN empresa e ON r.empresa_id = e.id
-- WHERE r.ano = 2025
-- GROUP BY e.id, e.razao_social;

-- Exemplo 3: Expirar negociações pendentes (chamar via cron/event scheduler)
-- CALL sp_expirar_negociacoes(@total);
-- SELECT @total;

-- Exemplo 4: Liberar slots de reserva expirados (chamar a cada minuto)
-- CALL sp_liberar_slots_expirados(@total);
-- SELECT @total;

-- ===========================================
