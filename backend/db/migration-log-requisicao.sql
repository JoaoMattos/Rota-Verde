-- =============================================================
-- ROTA VERDE — Migration: registro das chamadas a API
-- Tabela `log_requisicao`, lida pelo painel de administracao
-- Data: 2026-10-22
-- MySQL 5.7 compativel
--
-- O que esta migration faz:
--
--   1. cria `log_requisicao`, uma linha por chamada a API que
--      MUDA algo (POST, PUT, PATCH, DELETE), que deu ERRO (4xx,
--      5xx) ou que foi LENTA (2 s ou mais).
--
-- E so isso. Uma tabela nova; nenhuma tabela existente e tocada.
--
-- POR QUE NAO GRAVAR TAMBEM OS GET BEM-SUCEDIDOS
--
--   Todo usuario logado consulta GET /notificacoes a cada 10 s.
--   Gravar isso daria cerca de 8.600 linhas por usuario por dia,
--   todas iguais, sem dizer nada sobre o que aconteceu no sistema.
--   As medidas de volume (quantas chamadas, latencia) ja existem
--   em memoria, na tela Saude. Se um dia for preciso gravar tudo,
--   a variavel LOG_REQUISICOES_TODAS=true no servico da Render liga
--   isso sem mudar o banco.
--
-- POR QUE NAO HA CHAVE ESTRANGEIRA PARA `usuario`
--
--   O registro precisa sobreviver a exclusao da conta. Uma FK com
--   ON DELETE SET NULL apagaria justamente o "quem fez", e uma FK
--   com CASCADE apagaria o registro inteiro. Sem FK, a linha guarda
--   o id e o painel mostra "conta removida" quando nao o encontra.
--
-- POR QUE O CORPO DA REQUISICAO NAO E GRAVADO
--
--   O corpo carrega senha (login, cadastro, troca de senha), foto
--   em base64 de ate 2 MB (entrega, anexo do chat) e dado pessoal.
--   Grava-se metodo, caminho, situacao, duracao, quem e de onde. Na
--   resposta de erro, so a mensagem devolvida ao cliente.
--
-- RETENCAO
--
--   O proprio servico apaga linhas com mais de 90 dias, no maximo
--   uma vez por hora (LOG_REQUISICOES_RETENCAO_DIAS muda o prazo).
--   Diferente de `log_auditoria`, esta tabela NAO tem trigger que
--   impeca DELETE: ela e operacional, nao trilha de auditoria.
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
-- ORDEM: esta migration pode rodar ANTES ou DEPOIS do backend
-- novo subir. Sem a tabela, a API continua funcionando: o registro
-- e desligado por 10 minutos a cada tentativa que falha, e a tela
-- Logs do painel avisa que a tabela nao existe.
-- =============================================================

SET NAMES utf8mb4;

SET @bd := DATABASE();

SELECT CONCAT('Aplicando no banco: ',
              IFNULL(@bd, '>>> NENHUM BANCO SELECIONADO — PARE <<<')) AS passo;

CREATE TABLE IF NOT EXISTS log_requisicao (
    id           INT          NOT NULL AUTO_INCREMENT,
    metodo       VARCHAR(10)  NOT NULL COMMENT 'GET, POST, PUT, PATCH, DELETE',
    rota         VARCHAR(200) NOT NULL COMMENT 'Caminho normalizado, ids trocados por :id',
    caminho      VARCHAR(500) NOT NULL COMMENT 'Caminho real, sem query string',
    status       SMALLINT     NOT NULL COMMENT 'Codigo HTTP da resposta',
    duracao_ms   INT          NOT NULL COMMENT 'Tempo de resposta em milissegundos',
    usuario_id   INT          NULL     COMMENT 'Quem chamou. Sem FK de proposito (ver cabecalho)',
    entidade     VARCHAR(50)  NULL     COMMENT 'Entidade lida do caminho: coleta, pagamento, negociacao...',
    entidade_id  INT          NULL     COMMENT 'Id da entidade lido do caminho',
    erro         VARCHAR(500) NULL     COMMENT 'Mensagem de erro devolvida ao cliente',
    ip_address   VARCHAR(45)  NULL,
    user_agent   VARCHAR(500) NULL,
    criado_em    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_logreq_criado_em (criado_em),
    KEY idx_logreq_usuario (usuario_id, criado_em),
    KEY idx_logreq_entidade (entidade, entidade_id),
    KEY idx_logreq_status (status, criado_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Chamadas a API que mudam algo, deram erro ou foram lentas. Lida pelo painel de administracao.';

-- =============================================================
-- CONFERENCIA
--
-- Se qualquer linha disser FALTA, a migracao nao terminou.
-- =============================================================

SET @c1 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA')
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'log_requisicao');

SET @c2 := (SELECT IF(COUNT(*) = 13, 'ok', CONCAT('FALTA (', COUNT(*), ' de 13 colunas)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'log_requisicao');

SET @c3 := (SELECT IF(COUNT(DISTINCT INDEX_NAME) = 5, 'ok', CONCAT('FALTA (', COUNT(DISTINCT INDEX_NAME), ' de 5 indices)'))
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'log_requisicao');

-- log_auditoria continua existindo: o painel le as duas.
SET @c4 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA (log_auditoria nao existe; telas de auditoria vao falhar)')
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'log_auditoria');

SELECT 'log_requisicao existe' AS item, @c1 AS situacao
UNION ALL
SELECT 'log_requisicao tem as 13 colunas' AS item, @c2 AS situacao
UNION ALL
SELECT 'log_requisicao tem os 5 indices (PRIMARY + 4)' AS item, @c3 AS situacao
UNION ALL
SELECT 'log_auditoria existe (dependencia do painel)' AS item, @c4 AS situacao;
