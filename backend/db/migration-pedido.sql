-- =============================================================
-- ROTA VERDE — Migration: pedidos (rastreio de cada compra)
-- Tabelas `pedido` e `pedido_evento`, lidas pelo painel de administracao
-- Data: 2026-10-24
-- MySQL 5.7 compativel
--
-- O que esta migration faz:
--
--   1. cria `pedido`: uma linha por COMPRA. A coleta e o anuncio; o pedido
--      nasce quando o preco fecha (preco fixo aceito ou proposta aceita) e
--      termina concluido ou cancelado. O id e o numero sequencial do pedido,
--      exibido como PED-000001.
--   2. cria `pedido_evento`: cada troca de status do pedido.
--
-- Nenhuma tabela existente e alterada.
--
-- OS PEDIDOS DAS COMPRAS QUE JA EXISTEM
--
--   Nao sao criados por este script. A API, ao subir (e o painel, no botao
--   "Sincronizar"), percorre as coletas com comprador e cria um pedido para
--   cada compra em andamento ou concluida, em ordem cronologica, com origem
--   "reconstituido". Compras canceladas antes desta tabela existir nao deixam
--   rastro suficiente para virar pedido e ficam de fora.
--
-- POR QUE `aberto` E NULO NOS ENCERRADOS
--
--   O indice unico (coleta_id, aberto) garante um so pedido ABERTO por
--   coleta, mesmo com duas requisicoes simultaneas. O MySQL aceita varios
--   NULL num indice unico, entao os pedidos encerrados nao colidem entre si.
--
-- =============================================================
-- SELECIONE O BANCO ANTES DE RODAR.
--
-- Este arquivo NAO tem `USE banco;` de proposito: serve aos tres
-- ambientes. No phpMyAdmin, clique no NOME DO BANCO na barra
-- lateral antes de abrir a aba Importar. O topo da pagina tem que
-- dizer "Banco de dados: joao1748_rotaverde_dev".
--
-- PODE RODAR MAIS DE UMA VEZ: CREATE TABLE IF NOT EXISTS.
--
-- Mesma regra das outras migrations: nenhum SELECT de topo le
-- information_schema (o phpMyAdmin troca de contexto e o usuario
-- efemero do cPanel perde a permissao — #1044). Consultas ao
-- catalogo so dentro de SET @x := (SELECT ...).
--
-- ORDEM: pode rodar ANTES ou DEPOIS do backend novo subir. Sem as
-- tabelas, a API continua funcionando: o rastreio de pedidos se
-- desliga por 10 minutos a cada tentativa que falha, e a tela
-- Pedidos do painel avisa que a migracao nao foi aplicada.
-- =============================================================

SET NAMES utf8mb4;

SET @bd := DATABASE();

SELECT CONCAT('Aplicando no banco: ',
              IFNULL(@bd, '>>> NENHUM BANCO SELECIONADO — PARE <<<')) AS passo;

CREATE TABLE IF NOT EXISTS pedido (
    id                  INT          NOT NULL AUTO_INCREMENT COMMENT 'Numero sequencial do pedido (PED-000001)',
    coleta_id           INT          NOT NULL COMMENT 'O anuncio comprado',
    comprador_id        INT          NOT NULL,
    vendedor_id         INT          NOT NULL,
    status              VARCHAR(30)  NOT NULL COMMENT 'aguardando_agendamento, aguardando_aceite, aguardando_pagamento, aguardando_transportadora, pronto_para_coleta, em_transporte, concluido, cancelado',
    origem              VARCHAR(20)  NOT NULL COMMENT 'preco_fixo, proposta ou reconstituido',
    aberto              TINYINT(1)   NULL DEFAULT 1 COMMENT '1 enquanto aberto; NULL depois de encerrado',
    motivo_encerramento VARCHAR(255) NULL,
    iniciado_em         DATETIME     NOT NULL COMMENT 'Quando o preco fechou',
    encerrado_em        DATETIME     NULL,
    criado_em           DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_pedido_coleta_aberto (coleta_id, aberto),
    KEY idx_pedido_status (status),
    KEY idx_pedido_comprador (comprador_id),
    KEY idx_pedido_vendedor (vendedor_id),
    KEY idx_pedido_iniciado_em (iniciado_em),
    CONSTRAINT fk_pedido_coleta FOREIGN KEY (coleta_id) REFERENCES coleta (id) ON DELETE CASCADE,
    CONSTRAINT fk_pedido_comprador FOREIGN KEY (comprador_id) REFERENCES usuario (id) ON DELETE CASCADE,
    CONSTRAINT fk_pedido_vendedor FOREIGN KEY (vendedor_id) REFERENCES usuario (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Cada compra fechada no Rota Verde, com numero sequencial e status do fluxo.';

CREATE TABLE IF NOT EXISTS pedido_evento (
    id         INT          NOT NULL AUTO_INCREMENT,
    pedido_id  INT          NOT NULL,
    de         VARCHAR(30)  NULL,
    para       VARCHAR(30)  NOT NULL,
    detalhe    VARCHAR(255) NULL,
    criado_em  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_pedido_evento_pedido (pedido_id, criado_em),
    CONSTRAINT fk_pedido_evento_pedido FOREIGN KEY (pedido_id) REFERENCES pedido (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Historico de status de cada pedido.';

-- =============================================================
-- CONFERENCIA
--
-- Se qualquer linha disser FALTA, a migracao nao terminou.
-- =============================================================

SET @c1 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA')
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'pedido');

SET @c2 := (SELECT IF(COUNT(*) = 12, 'ok', CONCAT('FALTA (', COUNT(*), ' de 12 colunas)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'pedido');

SET @c3 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA')
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'pedido'
   AND INDEX_NAME = 'uq_pedido_coleta_aberto' AND SEQ_IN_INDEX = 1 AND NON_UNIQUE = 0);

SET @c4 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA')
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'pedido_evento');

SET @c5 := (SELECT IF(COUNT(*) = 6, 'ok', CONCAT('FALTA (', COUNT(*), ' de 6 colunas)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'pedido_evento');

SELECT 'pedido existe' AS item, @c1 AS situacao
UNION ALL
SELECT 'pedido tem as 12 colunas' AS item, @c2 AS situacao
UNION ALL
SELECT 'pedido tem o indice unico de pedido aberto por coleta' AS item, @c3 AS situacao
UNION ALL
SELECT 'pedido_evento existe' AS item, @c4 AS situacao
UNION ALL
SELECT 'pedido_evento tem as 6 colunas' AS item, @c5 AS situacao;
