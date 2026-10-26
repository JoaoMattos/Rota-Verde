-- =============================================================
-- ROTA VERDE — Migration: posicao da carga em transito
-- Tabela `coleta_posicao`, escrita pelo aplicativo da transportadora
-- e lida pelo comprador (issue #75)
-- Data: 2026-10-26
-- MySQL 5.7 compativel
--
-- O que esta migration faz:
--
--   1. cria `coleta_posicao`, UMA linha por coleta, com a ultima
--      posicao que a transportadora enviou.
--
-- E so isso. Uma tabela nova; nenhuma tabela existente e tocada.
--
-- E DADO DE LOCALIZACAO DE UM TRABALHADOR. Por isso a tabela e a mais
-- enxuta que serve ao comprador:
--
--   - UMA linha por coleta, e cada envio SOBRESCREVE a anterior. Nao
--     existe historico de trajeto: o comprador precisa saber onde o
--     caminhao esta, nao por onde ele passou.
--   - a linha so existe com a coleta `em_transito`. O servico a apaga
--     quando a coleta sai desse estado e quando a transportadora para
--     de compartilhar. Nao ha agendador no projeto: a varredura roda a
--     cada escrita ou leitura de posicao, entao uma linha de uma coleta
--     ja entregue pode ficar ate o proximo uso do recurso por qualquer
--     pessoa. ON DELETE CASCADE cobre o caso de a coleta ser apagada.
--   - `consentimento_versao` guarda a versao do texto que a pessoa
--     aceitou no aplicativo antes do primeiro envio. A prova do aceite
--     (quem, quando, qual versao) vai para `log_auditoria`, que nao
--     carrega coordenada e sobrevive a linha.
--
-- POR QUE NAO HA UMA TABELA DE HISTORICO
--
--   Guardar o trajeto permitiria reconstruir a rotina de uma pessoa
--   (onde dorme, onde almoca). Nenhuma tela precisa disso, e dado que
--   nao existe nao vaza. Se um dia for preciso provar uma entrega, a
--   evidencia e a foto com a posicao do check-in (`rota_coleta`), um
--   ponto, e nao um rastro.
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
-- ORDEM: esta migration tem que rodar ANTES de o backend novo
-- ser usado por um aplicativo que envie posicao. Sem a tabela, as
-- rotas /posicao respondem erro 500 (o servico nao esconde a
-- ausencia da tabela: posicao perdida sem aviso seria pior que erro).
-- O resto da API nao depende dela.
-- =============================================================

SET NAMES utf8mb4;

SET @bd := DATABASE();

SELECT CONCAT('Aplicando no banco: ',
              IFNULL(@bd, '>>> NENHUM BANCO SELECIONADO — PARE <<<')) AS passo;

CREATE TABLE IF NOT EXISTS coleta_posicao (
    coleta_id             INT          NOT NULL COMMENT 'Uma linha por coleta; cada envio sobrescreve',
    transportadora_id     INT          NOT NULL COMMENT 'Quem enviou. Se a carga mudar de transportadora, a linha antiga e descartada',
    latitude              DOUBLE       NOT NULL,
    longitude             DOUBLE       NOT NULL,
    precisao_m            DOUBLE       NULL     COMMENT 'Raio de incerteza informado pelo aparelho, em metros',
    registrada_em         DATETIME     NOT NULL COMMENT 'Quando o aparelho leu a posicao',
    consentimento_versao  VARCHAR(20)  NOT NULL COMMENT 'Versao do texto aceito no aplicativo',
    iniciada_em           DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'Primeiro envio desta coleta',
    atualizado_em         DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (coleta_id),
    KEY idx_coleta_posicao_atualizado (atualizado_em),
    CONSTRAINT fk_coleta_posicao_coleta FOREIGN KEY (coleta_id)
        REFERENCES coleta (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Ultima posicao da carga em transito. Sem historico de trajeto; apagada ao sair de em_transito.';

-- =============================================================
-- CONFERENCIA
--
-- Se qualquer linha disser FALTA, a migracao nao terminou.
-- =============================================================

SET @c1 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA')
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'coleta_posicao');

SET @c2 := (SELECT IF(COUNT(*) = 9, 'ok', CONCAT('FALTA (', COUNT(*), ' de 9 colunas)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'coleta_posicao');

SET @c3 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA')
  FROM information_schema.TABLE_CONSTRAINTS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'coleta_posicao'
   AND CONSTRAINT_NAME = 'fk_coleta_posicao_coleta' AND CONSTRAINT_TYPE = 'FOREIGN KEY');

SELECT 'coleta_posicao existe' AS item, @c1 AS situacao
UNION ALL
SELECT 'coleta_posicao tem as 9 colunas' AS item, @c2 AS situacao
UNION ALL
SELECT 'coleta_posicao tem a chave estrangeira para coleta' AS item, @c3 AS situacao;
