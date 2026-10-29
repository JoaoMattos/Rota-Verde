-- =============================================================
-- ROTA VERDE — Migration: bloqueio de pessoas
-- Tabela `bloqueio_usuario`, usada por POST/GET/DELETE /bloqueios
-- Data: 2026-10-29
-- MySQL 5.7 compativel
--
-- O que esta migration faz:
--
--   cria `bloqueio_usuario`: uma linha por par (quem bloqueou, quem foi
--   bloqueado). O aplicativo oferece "Bloquear" na conversa e a lista em
--   Privacidade (diretriz 1.2 da Apple, para todo app com conteudo de outras
--   pessoas).
--
-- Nenhuma tabela existente e alterada.
--
-- O QUE O BLOQUEIO FAZ (e o que nao faz)
--
--   - As mensagens novas da pessoa bloqueada nao chegam a quem bloqueou, e a
--     conversa sai da lista dela quando todas as outras partes foram
--     bloqueadas.
--   - Compras e entregas em andamento NAO sao canceladas: o bloqueio e so de
--     mensagem. As mensagens do sistema (marcos da compra) continuam.
--   - A pessoa bloqueada NAO e avisada.
--
-- CHAVES ESTRANGEIRAS
--
--   As duas apontam para `usuario` com ON DELETE CASCADE. A exclusao de conta
--   (DELETE /users/me) NAO apaga a linha do usuario: ela anonimiza e remove
--   os bloqueios dos dois lados. `coleta_id` e so contexto, sem FK: a coleta
--   pode sumir e o registro do bloqueio continua valendo para a equipe.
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
-- tabela, o chat ignora o bloqueio em silencio, as rotas /bloqueios
-- respondem 503 e o health nao anuncia o recurso.
-- =============================================================

SET NAMES utf8mb4;

SET @bd := DATABASE();

SELECT CONCAT('Aplicando no banco: ',
              IFNULL(@bd, '>>> NENHUM BANCO SELECIONADO — PARE <<<')) AS passo;

CREATE TABLE IF NOT EXISTS bloqueio_usuario (
    id            INT       NOT NULL AUTO_INCREMENT,
    bloqueador_id INT       NOT NULL COMMENT 'Quem bloqueou',
    bloqueado_id  INT       NOT NULL COMMENT 'Quem foi bloqueado',
    coleta_id     INT       NULL COMMENT 'Contexto: a conversa de onde bloqueou. Sem FK',
    criado_em     DATETIME  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_bloqueio_par (bloqueador_id, bloqueado_id),
    KEY idx_bloqueio_bloqueado (bloqueado_id),
    CONSTRAINT fk_bloqueio_bloqueador FOREIGN KEY (bloqueador_id)
        REFERENCES usuario (id) ON DELETE CASCADE,
    CONSTRAINT fk_bloqueio_bloqueado FOREIGN KEY (bloqueado_id)
        REFERENCES usuario (id) ON DELETE CASCADE
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_unicode_ci;

-- Conferencia: as tres linhas devem dizer 'ok'.
SET @c1 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALHOU')
              FROM information_schema.tables
             WHERE table_schema = @bd
               AND table_name = 'bloqueio_usuario');
SET @c2 := (SELECT IF(COUNT(DISTINCT index_name) >= 3, 'ok', 'FALHOU')
              FROM information_schema.statistics
             WHERE table_schema = @bd
               AND table_name = 'bloqueio_usuario'
               AND index_name IN ('PRIMARY',
                                  'uq_bloqueio_par',
                                  'idx_bloqueio_bloqueado'));
SET @c3 := (SELECT IF(COUNT(*) = 2, 'ok', 'FALHOU')
              FROM information_schema.table_constraints
             WHERE table_schema = @bd
               AND table_name = 'bloqueio_usuario'
               AND constraint_type = 'FOREIGN KEY');

SELECT 'bloqueio_usuario existe' AS item, @c1 AS situacao
UNION ALL
SELECT 'bloqueio_usuario tem a chave primaria e os 2 indices' AS item, @c2 AS situacao
UNION ALL
SELECT 'bloqueio_usuario tem as 2 chaves estrangeiras' AS item, @c3 AS situacao;
