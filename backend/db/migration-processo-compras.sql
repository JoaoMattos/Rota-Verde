-- =============================================================
-- ROTA VERDE — Migration: Processo de Compras
-- Data: 2026-05-14
-- MySQL 5.7 compatível
-- =============================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- =============================================================
-- BLOCO 1: Alterar enum modelo_preco na coleta
-- =============================================================

ALTER TABLE coleta 
MODIFY COLUMN modelo_preco ENUM('fixo','fixo_negociavel','negociavel') NOT NULL DEFAULT 'fixo';

-- =============================================================
-- BLOCO 2: Adicionar campos na coleta
-- =============================================================

ALTER TABLE coleta 
ADD COLUMN formas_pagamento JSON DEFAULT NULL AFTER quantidade_estimada;

ALTER TABLE coleta 
ADD COLUMN expira_em DATETIME NULL AFTER formas_pagamento;

CREATE INDEX idx_coleta_expira_em ON coleta(expira_em);

-- =============================================================
-- BLOCO 3: Adicionar campo na disponibilidade
-- =============================================================

ALTER TABLE disponibilidade 
ADD COLUMN tipos_logistica JSON NULL AFTER hora_fim;

-- =============================================================
-- BLOCO 4: Alterar proposta_transporte
-- =============================================================

-- Dropar FK antiga (nome real gerado pelo Prisma)
ALTER TABLE proposta_transporte 
DROP FOREIGN KEY proposta_transporte_transportadora_id_fkey;

-- Tornar transportadora_id opcional
ALTER TABLE proposta_transporte 
MODIFY COLUMN transportadora_id INTEGER NULL;

-- Recriar FK como opcional (SET NULL em vez de CASCADE)
ALTER TABLE proposta_transporte 
ADD CONSTRAINT proposta_transporte_transportadora_id_fkey 
FOREIGN KEY (transportadora_id) REFERENCES usuario(id) ON DELETE SET NULL;

-- Tornar valor_frete opcional
ALTER TABLE proposta_transporte 
MODIFY COLUMN valor_frete DECIMAL(12, 2) NULL;

-- Adicionar novos campos
ALTER TABLE proposta_transporte 
ADD COLUMN solicitante_id INTEGER NOT NULL AFTER coleta_id;

ALTER TABLE proposta_transporte 
ADD COLUMN modelo_preco_transporte VARCHAR(20) NOT NULL DEFAULT 'fixo' AFTER solicitante_id;

ALTER TABLE proposta_transporte 
ADD COLUMN valor_frete_proposto DECIMAL(12, 2) NULL AFTER valor_frete;

-- FK e index para solicitante
ALTER TABLE proposta_transporte 
ADD CONSTRAINT proposta_transporte_solicitante_id_fkey 
FOREIGN KEY (solicitante_id) REFERENCES usuario(id) ON DELETE CASCADE;

CREATE INDEX idx_proposta_transporte_solicitante ON proposta_transporte(solicitante_id);

-- =============================================================
-- BLOCO 5: Alterar enum notificacao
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
    'lembrete'
) NOT NULL;

-- =============================================================
-- BLOCO 6: Criar tabela transacao
-- =============================================================

CREATE TABLE IF NOT EXISTS transacao (
    id                  INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id           INTEGER NOT NULL UNIQUE,
    comprador_id        INTEGER NOT NULL,
    vendedor_id         INTEGER NOT NULL,
    transportadora_id   INTEGER NULL,
    valor_compra        DECIMAL(12, 2) NOT NULL,
    comissao_comprador  DECIMAL(12, 2) NOT NULL,
    comissao_vendedor   DECIMAL(12, 2) NOT NULL,
    valor_frete         DECIMAL(12, 2) NULL,
    comissao_transporte DECIMAL(12, 2) NULL,
    total_plataforma    DECIMAL(12, 2) NOT NULL,
    criado_em           DATETIME NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_transacao_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    INDEX idx_transacao_comprador (comprador_id),
    INDEX idx_transacao_vendedor (vendedor_id),
    INDEX idx_transacao_criado_em (criado_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- =============================================================
-- FIM
-- =============================================================

SET FOREIGN_KEY_CHECKS = 1;

SELECT 'Migration processo-compras aplicada com sucesso!' AS resultado;
