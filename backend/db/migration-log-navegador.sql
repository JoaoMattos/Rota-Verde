-- =============================================================
-- ROTA VERDE — Migration: log do navegador
-- Tabela `log_navegador`, lida pela aba "Navegador" da tela Logs do painel
-- Data: 2026-10-24
-- MySQL 5.7 compativel
--
-- O que esta migration faz:
--
--   cria `log_navegador`: uma linha por erro que acontece DENTRO do
--   navegador de quem usa o Rota Verde — tela que quebra, erro de
--   JavaScript, chamada que nao chega a API, servico externo (CEP, mapa)
--   que responde erro, arquivo da pagina que nao carrega.
--
-- Nenhuma tabela existente e alterada.
--
-- POR QUE UMA TABELA NOVA
--
--   `log_requisicao` so ve o que CHEGA a API. Em 24/10/2026 um CEP
--   inexistente deixou a tela de cadastro em branco: o erro aconteceu no
--   navegador, a consulta de CEP foi a um servico de fora, e o painel nao
--   mostrou nada. Agora o front relata esses erros por
--   POST /api/logs/navegador.
--
-- SEM chave estrangeira para `usuario`, pelo mesmo motivo de
-- log_requisicao: o registro sobrevive a exclusao da conta.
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
-- ORDEM: pode rodar ANTES ou DEPOIS do backend novo subir. Sem a
-- tabela, a API continua funcionando: o registro do navegador se
-- desliga por 10 minutos a cada tentativa que falha, e a aba
-- Navegador do painel avisa que a migracao nao foi aplicada.
-- =============================================================

SET NAMES utf8mb4;

SET @bd := DATABASE();

SELECT CONCAT('Aplicando no banco: ',
              IFNULL(@bd, '>>> NENHUM BANCO SELECIONADO — PARE <<<')) AS passo;

CREATE TABLE IF NOT EXISTS log_navegador (
    id           INT           NOT NULL AUTO_INCREMENT,
    tipo         VARCHAR(30)   NOT NULL COMMENT 'tela, erro_js, promessa, rede, servico_externo, recurso ou carregamento',
    mensagem     VARCHAR(500)  NOT NULL,
    detalhe      TEXT          NULL COMMENT 'Pilha do erro; numa tela quebrada, tambem a pilha de componentes',
    url          VARCHAR(500)  NULL COMMENT 'Endereco da chamada ou do arquivo, sem query string',
    metodo       VARCHAR(10)   NULL,
    status       SMALLINT      NULL,
    tela         VARCHAR(100)  NULL COMMENT 'Tela do app aberta no momento',
    pagina       VARCHAR(300)  NULL,
    versao       VARCHAR(30)   NULL COMMENT 'Versao do front (o ?v= do index.html)',
    ocorrencias  INT           NOT NULL DEFAULT 1 COMMENT 'O mesmo erro repetido no mesmo envio vira um registro so',
    usuario_id   INT           NULL,
    ip_address   VARCHAR(45)   NULL,
    user_agent   VARCHAR(500)  NULL,
    ocorrido_em  DATETIME      NOT NULL COMMENT 'Hora no relogio do aparelho (corrigida pelo servidor se absurda)',
    criado_em    DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_lognav_criado_em (criado_em),
    KEY idx_lognav_tipo (tipo, criado_em),
    KEY idx_lognav_usuario (usuario_id, criado_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Erros que acontecem no navegador de quem usa o Rota Verde.';

-- =============================================================
-- CONFERENCIA
--
-- Se qualquer linha disser FALTA, a migracao nao terminou.
-- =============================================================

SET @c1 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA')
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'log_navegador');

SET @c2 := (SELECT IF(COUNT(*) = 16, 'ok', CONCAT('FALTA (', COUNT(*), ' de 16 colunas)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'log_navegador');

SET @c3 := (SELECT IF(COUNT(DISTINCT INDEX_NAME) = 3, 'ok', CONCAT('FALTA (', COUNT(DISTINCT INDEX_NAME), ' de 3 indices)'))
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'log_navegador'
   AND INDEX_NAME IN ('idx_lognav_criado_em', 'idx_lognav_tipo', 'idx_lognav_usuario'));

SELECT 'log_navegador existe' AS item, @c1 AS situacao
UNION ALL
SELECT 'log_navegador tem as 16 colunas' AS item, @c2 AS situacao
UNION ALL
SELECT 'log_navegador tem os 3 indices' AS item, @c3 AS situacao;
