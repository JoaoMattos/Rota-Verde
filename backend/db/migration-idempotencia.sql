-- =============================================================
-- ROTA VERDE — Migration: chave de idempotência
-- Tabela `chave_idempotencia`, usada pela fila de ações do aplicativo (#77)
-- Data: 2026-10-26
-- MySQL 5.7 compativel
--
-- O que esta migration faz:
--
--   cria `chave_idempotencia`: uma linha por ação que o aplicativo enviou
--   com o cabeçalho `Idempotency-Key`. A primeira execução grava a resposta
--   aqui; um reenvio com a mesma chave recebe a mesma resposta, sem executar
--   a operação de novo.
--
-- Nenhuma tabela existente e alterada.
--
-- POR QUE
--
--   O aplicativo guarda numa fila o que a pessoa fez sem sinal e reenvia
--   quando a conexão volta. Se a conexão cair DEPOIS de o servidor executar e
--   ANTES de a resposta chegar, o reenvio repetiria a operação: uma mensagem
--   duplicada. Sem esta tabela a API continua funcionando, e o aplicativo
--   simplesmente não enfileira as mensagens (o GET /health só anuncia
--   `recursos.idempotencia` quando a tabela existe).
--
-- SEM chave estrangeira para `usuario`: a limpeza e por vencimento (24 h).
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
-- ORDEM: pode rodar ANTES ou DEPOIS do backend novo subir. Antes da
-- tabela, o servico se desliga em silencio (as requisicoes seguem
-- como sempre) e o health nao anuncia o recurso.
-- =============================================================

SET NAMES utf8mb4;

SET @bd := DATABASE();

SELECT CONCAT('Aplicando no banco: ',
              IFNULL(@bd, '>>> NENHUM BANCO SELECIONADO — PARE <<<')) AS passo;

CREATE TABLE IF NOT EXISTS chave_idempotencia (
    id          INT           NOT NULL AUTO_INCREMENT,
    usuario_id  INT           NOT NULL,
    chave       VARCHAR(64)   NOT NULL COMMENT 'Idempotency-Key enviada pelo aplicativo',
    metodo      VARCHAR(10)   NOT NULL,
    caminho     VARCHAR(500)  NOT NULL COMMENT 'Caminho real, sem query string',
    corpo_hash  CHAR(64)      NOT NULL COMMENT 'SHA-256 do corpo: chave reaproveitada com outro corpo e erro',
    estado      VARCHAR(20)   NOT NULL COMMENT 'em_andamento ou concluida',
    status      SMALLINT      NULL COMMENT 'Codigo HTTP devolvido na primeira execucao',
    resposta    LONGTEXT      NULL COMMENT 'Corpo devolvido (ou um aviso, se grande demais)',
    criado_em   DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expira_em   DATETIME      NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uq_idempotencia_usuario_chave (usuario_id, chave),
    KEY idx_idempotencia_expira (expira_em)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_unicode_ci;

-- Conferencia: as duas linhas devem dizer 'ok'.
SET @c1 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALHOU')
              FROM information_schema.tables
             WHERE table_schema = @bd
               AND table_name = 'chave_idempotencia');
SET @c2 := (SELECT IF(COUNT(DISTINCT index_name) = 3, 'ok', 'FALHOU')
              FROM information_schema.statistics
             WHERE table_schema = @bd
               AND table_name = 'chave_idempotencia'
               AND index_name IN ('PRIMARY',
                                  'uq_idempotencia_usuario_chave',
                                  'idx_idempotencia_expira'));

SELECT 'chave_idempotencia existe' AS item, @c1 AS situacao
UNION ALL
SELECT 'chave_idempotencia tem a chave primaria e os 2 indices' AS item, @c2 AS situacao;
