-- =============================================================
-- ROTA VERDE — Migration: restante do fluxo de compra
-- Etapas 5 a 10 do Processo Futuro — Operação de Compra
-- Data: 2026-09-13
-- MySQL 5.7 compatível
--
-- ATENÇÃO A QUEM LÊ ESTES DADOS: a tabela `pagamento` registra
-- pagamentos SIMULADOS. Nenhuma linha dela corresponde a dinheiro
-- que tenha se movimentado. Não há provedor de pagamento
-- contratado neste projeto.
--
-- ESTE ARQUIVO NÃO É IDEMPOTENTE. Os blocos 1 e 2 usam
-- ALTER TABLE ADD COLUMN, que falha na segunda execução. Rode uma
-- vez só, na ordem dos blocos, e confira o resultado ao final.
-- =============================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- =============================================================
-- BLOCO 1: Preço do frete na coleta (etapa 6)
--
-- Quem define o frete é o vendedor, na criação do card. As duas
-- colunas entram como NULL, e não NOT NULL DEFAULT 0: as coletas
-- já publicadas não têm preço de frete, e zero nelas seria a
-- promessa de frete grátis que ninguém fez.
-- =============================================================

ALTER TABLE coleta
  ADD COLUMN preco_frete DECIMAL(12,2) NULL AFTER preco_final;

-- O que o sistema sugeriu no instante da criação, congelado.
-- Existe para calibrar os parâmetros da fórmula com dado real
-- mais adiante, sem reescrever o histórico quando eles mudarem.
ALTER TABLE coleta
  ADD COLUMN frete_sugerido DECIMAL(12,2) NULL AFTER preco_frete;

-- =============================================================
-- BLOCO 2: Fechamento financeiro na transação
-- =============================================================

-- Modalidade vigente no fechamento, congelada.
--
-- A conta do dinheiro depende dela. Ler de coleta.tipo_logistica
-- na hora de exibir o extrato deixaria o histórico financeiro
-- mudar junto com qualquer alteração posterior na coleta.
ALTER TABLE transacao
  ADD COLUMN tipo_logistica ENUM('retirada','entrega_gerador','terceirizada') NULL AFTER transportadora_id;

-- Frete que o próprio vendedor bancou ao entregar com meios dele.
--
-- Coluna separada de valor_frete de propósito: valor_frete é
-- frete pago a terceiro, e é sobre ele que incide a comissão de
-- 1% de transporte. Se os dois casos dividissem a mesma coluna, a
-- comissão passaria a ser cobrada sobre a entrega feita pelo
-- vendedor, que já paga o 1% do transporte por outra via.
ALTER TABLE transacao
  ADD COLUMN frete_absorvido_vendedor DECIMAL(12,2) NULL AFTER valor_frete;

-- Liga o registro de comissão ao registro de cobrança que valeu,
-- para ninguém precisar cruzar por coleta_id e adivinhar qual
-- tentativa de pagamento foi a boa. SET NULL porque a transação é
-- o registro contábil e não deve sumir se o pagamento for apagado.
ALTER TABLE transacao
  ADD COLUMN pagamento_id INTEGER NULL AFTER coleta_id;

-- =============================================================
-- BLOCO 3: Pagamento (etapa 8) — SIMULADO
--
-- Tabela nova, e não colunas na transacao, por três motivos:
--   1. a transacao é @unique por coleta e só nasce no fechamento;
--   2. pagamento tem tentativas (recusa, troca de meio, nova
--      tentativa), e uma linha por tentativa preserva o histórico
--      que um conjunto de colunas sobrescreveria;
--   3. copia-e-cola de Pix e bandeira de cartão não têm o que
--      fazer numa tabela de comissões.
-- =============================================================

CREATE TABLE IF NOT EXISTS pagamento (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id           INTEGER NOT NULL,
    comprador_id        INTEGER NOT NULL,
    vendedor_id         INTEGER NOT NULL,
    meio                ENUM('pix','credito','debito') NOT NULL,
    situacao            ENUM('aguardando','em_custodia','liberado','recusado','expirado','estornado','cancelado') NOT NULL DEFAULT 'aguardando',

    -- Marca de simulação gravada no dado, não só no código.
    -- DEFAULT 1 para que uma linha só possa afirmar movimentação
    -- real se alguém escrever 0 de propósito — coisa que nenhum
    -- código faz enquanto não houver provedor contratado.
    simulado            TINYINT(1) NOT NULL DEFAULT 1,
    provedor            VARCHAR(40) NOT NULL DEFAULT 'simulado',
    aviso               VARCHAR(120) NOT NULL DEFAULT 'PAGAMENTO SIMULADO - NENHUM VALOR FOI MOVIMENTADO',

    valor_material      DECIMAL(12,2) NOT NULL,
    valor_frete         DECIMAL(12,2) NULL,
    comissao_comprador  DECIMAL(12,2) NOT NULL,
    valor_total         DECIMAL(12,2) NOT NULL,
    tipo_logistica      ENUM('retirada','entrega_gerador','terceirizada') NULL,

    id_externo          VARCHAR(100) NULL,
    pix_copia_e_cola    VARCHAR(255) NULL COMMENT 'String de simulacao, propositalmente invalida: nenhum app bancario a reconhece',
    pix_expira_em       DATETIME NULL,
    cartao_bandeira     VARCHAR(20) NULL,
    cartao_final        CHAR(4) NULL COMMENT 'Digitos ficticios do catalogo de teste; nunca vem de digitacao do usuario',
    cartao_parcelas     TINYINT NULL,
    autorizacao         VARCHAR(60) NULL,
    motivo_recusa       VARCHAR(255) NULL,
    tentativa           TINYINT NOT NULL DEFAULT 1,

    criado_em           DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    pago_em             DATETIME NULL,
    liberado_em         DATETIME NULL,
    encerrado_em        DATETIME NULL,

    CONSTRAINT fk_pagamento_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    CONSTRAINT fk_pagamento_comprador FOREIGN KEY (comprador_id) REFERENCES usuario(id) ON DELETE CASCADE,
    CONSTRAINT fk_pagamento_vendedor FOREIGN KEY (vendedor_id) REFERENCES usuario(id) ON DELETE CASCADE,
    INDEX idx_pagamento_coleta (coleta_id),
    INDEX idx_pagamento_comprador (comprador_id),
    INDEX idx_pagamento_situacao (situacao),
    INDEX idx_pagamento_coleta_situacao (coleta_id, situacao)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='PAGAMENTOS SIMULADOS. Nenhum valor real foi movimentado. Ver etapa 8 do processo de compra.';

-- Amarra a transação ao pagamento depois que a tabela existe.
ALTER TABLE transacao
  ADD CONSTRAINT fk_transacao_pagamento
  FOREIGN KEY (pagamento_id) REFERENCES pagamento(id) ON DELETE SET NULL;

CREATE UNIQUE INDEX uk_transacao_pagamento ON transacao(pagamento_id);

-- =============================================================
-- BLOCO 4: Trilha de estados do pagamento
--
-- Precisa existir porque log_auditoria está no schema e nenhuma
-- linha do código escreve nele: não dá para apoiar a auditoria do
-- dinheiro numa tabela que ninguém alimenta. Cada evento repete a
-- marca `simulado`, de modo que ler o histórico já diz que nada
-- foi real.
-- =============================================================

CREATE TABLE IF NOT EXISTS pagamento_evento (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    pagamento_id  INTEGER NOT NULL,
    de            VARCHAR(20) NULL,
    para          VARCHAR(20) NOT NULL,
    ator          ENUM('comprador','vendedor','provedor','sistema') NOT NULL,
    ator_id       INTEGER NULL,
    detalhe       VARCHAR(255) NULL,
    simulado      TINYINT(1) NOT NULL DEFAULT 1,
    criado_em     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_pagamento_evento_pagamento FOREIGN KEY (pagamento_id) REFERENCES pagamento(id) ON DELETE CASCADE,
    INDEX idx_pagamento_evento_pagamento (pagamento_id, criado_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Trilha de estados de PAGAMENTOS SIMULADOS.';

-- =============================================================
-- BLOCO 5: Acesso do usuário a cada conversa (issue #52)
--
-- Sem esta tabela não há como dizer "esta conversa nunca foi
-- aberta por mim": mensagem.lida é um booleano único por
-- mensagem, a conversa pode ter três participantes, e pode não
-- ter mensagem nenhuma — que é justamente o caso da etapa 10, em
-- que o comprador cai numa conversa vazia.
-- =============================================================

CREATE TABLE IF NOT EXISTS conversa_leitura (
    id                 INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id          INTEGER NOT NULL,
    usuario_id         INTEGER NOT NULL,
    primeiro_acesso_em DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ultima_leitura_em  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uk_conversa_leitura (coleta_id, usuario_id),
    CONSTRAINT fk_conversa_leitura_coleta
        FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    CONSTRAINT fk_conversa_leitura_usuario
        FOREIGN KEY (usuario_id) REFERENCES usuario(id) ON DELETE CASCADE,
    INDEX idx_conversa_leitura_usuario (usuario_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Primeiro acesso e ultima leitura de cada usuario em cada conversa.';

-- =============================================================
-- BLOCO 6: Novos tipos de notificação
--
-- Obrigatório: criarNotificacao grava o tipo direto, e um valor
-- fora do ENUM estoura no INSERT.
--
-- Os valores novos vão no FIM da lista de propósito: o MySQL
-- guarda o índice numérico do ENUM, e inserir no meio remapearia
-- as linhas já gravadas.
-- =============================================================

ALTER TABLE notificacao
MODIFY COLUMN tipo ENUM(
    'nova_coleta',
    'coleta_agendada',
    'coleta_em_transito',
    'coleta_finalizada',
    'coleta_cancelada',
    'coleta_expirada',
    'nova_negociacao',
    'negociacao_aceita',
    'negociacao_recusada',
    'proposta_transporte',
    'transporte_aceito',
    'transporte_recusado',
    'compra_aceita',
    'compra_finalizada',
    'rota_atribuida',
    'rota_concluida',
    'mensagem_chat',
    'alerta_sistema',
    'lembrete',
    'venda_fechada_outro',
    'pagamento_pendente',
    'pagamento_confirmado',
    'pagamento_recusado',
    'pagamento_liberado',
    'pagamento_estornado'
) NOT NULL;

SET FOREIGN_KEY_CHECKS = 1;

-- =============================================================
-- CONFERÊNCIA
-- =============================================================

SELECT 'Migration fluxo-compra-completo aplicada.' AS resultado;

SELECT COUNT(*) AS colunas_novas_na_coleta
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = DATABASE()
   AND TABLE_NAME = 'coleta'
   AND COLUMN_NAME IN ('preco_frete','frete_sugerido');
-- esperado: 2

SELECT COUNT(*) AS tabelas_novas
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = DATABASE()
   AND TABLE_NAME IN ('pagamento','pagamento_evento','conversa_leitura');
-- esperado: 3
