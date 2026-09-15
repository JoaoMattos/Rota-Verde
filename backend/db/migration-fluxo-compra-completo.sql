-- =============================================================
-- ROTA VERDE — Migration: restante do fluxo de compra
-- Etapas 5 a 10 do Processo Futuro — Operação de Compra
-- Data: 2026-09-14
-- MySQL 5.7 compatível
--
-- ATENÇÃO A QUEM LÊ ESTES DADOS: a tabela `pagamento` registra
-- pagamentos SIMULADOS. Nenhuma linha dela corresponde a dinheiro
-- que tenha se movimentado. Não há provedor de pagamento
-- contratado neste projeto.
--
-- =============================================================
-- SELECIONE O BANCO ANTES DE RODAR.
--
-- Este arquivo NÃO tem `USE banco;` de propósito: ele serve aos
-- três ambientes (dev, qas, prd), e fixar o nome aqui faria o
-- arquivo rodar no lugar errado se alguém esquecesse de trocar.
--
-- A consequência é que ele precisa de um banco já selecionado na
-- conexão. Sem isso, `DATABASE()` volta NULL e a primeira
-- instrução falha com:
--     #1046 - Nenhum banco de dados foi selecionado
--
-- No phpMyAdmin: clique no NOME DO BANCO na barra lateral antes
-- de abrir a aba Importar. O topo da página tem que dizer
-- "Servidor: localhost » Banco de dados: joao1748_rotaverde_dev".
-- Se disser "Importando para o servidor atual", está no lugar
-- errado e vai falhar.
--
-- Na linha de comando:  mysql NOME_DO_BANCO < este-arquivo.sql
-- =============================================================
--
-- PODE RODAR MAIS DE UMA VEZ. Cada passo confere antes se já foi
-- aplicado, via information_schema, e pula o que já existe. Se a
-- execução for interrompida no meio — timeout, conexão caindo —
-- basta rodar o arquivo de novo: ele retoma de onde parou.
--
-- Não usa DELIMITER nem stored procedure de propósito: assim roda
-- igual no cliente de linha de comando, no phpMyAdmin e em
-- qualquer ferramenta gráfica.
--
-- No fim há uma conferência que diz, item por item, o que está
-- aplicado. Leia a saída antes de dar a migração por concluída.
-- =============================================================

SET NAMES utf8mb4;

-- -------------------------------------------------------------
-- O nome do banco e capturado AQUI, uma vez so, e nao consultado
-- com DATABASE() a cada passo.
--
-- Motivo, descoberto ao rodar isto de verdade em 15/09/2026: o
-- phpMyAdmin troca o contexto da conexao para `information_schema`
-- quando a consulta aponta para la. A partir daquele ponto
-- DATABASE() deixa de valer o banco escolhido, as guardas passam a
-- dizer "nao existe" para coluna que existe, e a segunda execucao
-- tentaria criar tudo de novo — quebrando exatamente a
-- idempotencia que este arquivo promete.
--
-- Esta linha nao consulta tabela nenhuma, entao roda no contexto
-- certo.
-- -------------------------------------------------------------
SET @bd := DATABASE();

-- Primeira coisa que aparece na saída: em qual banco isto vai mexer.
-- Confira antes de ler o resto. Se disser que não há banco escolhido,
-- pare aqui — o que vem depois vai falhar com #1046 de qualquer jeito.
SELECT CONCAT('Aplicando no banco: ',
              IFNULL(@bd, '>>> NENHUM BANCO SELECIONADO — PARE <<<')) AS passo;

-- =============================================================
-- BLOCO 1: Preço do frete na coleta (etapa 6)
--
-- Quem define o frete é o vendedor, na criação do card. As duas
-- colunas entram como NULL, e não NOT NULL DEFAULT 0: as coletas
-- já publicadas não têm preço de frete, e zero nelas seria a
-- promessa de frete grátis que ninguém fez.
-- =============================================================

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'coleta' AND COLUMN_NAME = 'preco_frete');
SET @sql := IF(@ja = 0,
  'ALTER TABLE coleta ADD COLUMN preco_frete DECIMAL(12,2) NULL AFTER preco_final',
  'SELECT ''coleta.preco_frete: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- O que o sistema sugeriu no instante da criação, congelado.
-- Existe para calibrar os parâmetros da fórmula com dado real
-- mais adiante, sem reescrever o histórico quando eles mudarem.
SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'coleta' AND COLUMN_NAME = 'frete_sugerido');
SET @sql := IF(@ja = 0,
  'ALTER TABLE coleta ADD COLUMN frete_sugerido DECIMAL(12,2) NULL AFTER preco_frete',
  'SELECT ''coleta.frete_sugerido: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- -------------------------------------------------------------
-- Resgate do frete já acordado nas coletas que estão no meio do
-- caminho.
--
-- Sem isto, uma coleta que já escolheu transportadora sob o fluxo
-- antigo ficaria com preco_frete NULL, e o novo cálculo cobraria
-- frete ZERO do comprador — deixando a transportadora, que já
-- aceitou um valor, sem receber nada. O valor acordado está em
-- proposta_transporte; trazemos ele para a coleta.
-- -------------------------------------------------------------

UPDATE coleta c
  JOIN proposta_transporte p
    ON p.coleta_id = c.id
   AND p.status = 'aceita'
   AND p.valor_frete IS NOT NULL
   SET c.preco_frete = p.valor_frete
 WHERE c.preco_frete IS NULL;

SELECT CONCAT('Coletas que herdaram o frete ja acordado: ', ROW_COUNT()) AS passo;

-- =============================================================
-- BLOCO 2: Fechamento financeiro na transação
-- =============================================================

-- Modalidade vigente no fechamento, congelada.
--
-- A conta do dinheiro depende dela. Ler de coleta.tipo_logistica
-- na hora de exibir o extrato deixaria o histórico financeiro
-- mudar junto com qualquer alteração posterior na coleta.
SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'transacao' AND COLUMN_NAME = 'tipo_logistica');
SET @sql := IF(@ja = 0,
  'ALTER TABLE transacao ADD COLUMN tipo_logistica ENUM(''retirada'',''entrega_gerador'',''terceirizada'') NULL AFTER transportadora_id',
  'SELECT ''transacao.tipo_logistica: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- Frete que o próprio vendedor bancou ao entregar com meios dele.
--
-- Coluna separada de valor_frete de propósito: valor_frete é
-- frete pago a terceiro, e é sobre ele que incide a comissão de
-- 1% de transporte. Se os dois casos dividissem a mesma coluna, a
-- comissão passaria a ser cobrada sobre a entrega feita pelo
-- vendedor, que já paga o 1% do transporte por outra via.
SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'transacao' AND COLUMN_NAME = 'frete_absorvido_vendedor');
SET @sql := IF(@ja = 0,
  'ALTER TABLE transacao ADD COLUMN frete_absorvido_vendedor DECIMAL(12,2) NULL AFTER valor_frete',
  'SELECT ''transacao.frete_absorvido_vendedor: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- Liga o registro de comissão ao registro de cobrança que valeu,
-- para ninguém precisar cruzar por coleta_id e adivinhar qual
-- tentativa de pagamento foi a boa.
SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'transacao' AND COLUMN_NAME = 'pagamento_id');
SET @sql := IF(@ja = 0,
  'ALTER TABLE transacao ADD COLUMN pagamento_id INTEGER NULL AFTER coleta_id',
  'SELECT ''transacao.pagamento_id: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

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

    -- Os DEFAULT de `provedor` e `aviso` existem SÓ no banco, de
    -- propósito: no schema.prisma os dois campos são obrigatórios
    -- e sem default, porque o valor tem de vir do provedor ligado,
    -- e não de uma constante. O default aqui é a última linha de
    -- defesa — se algum dia alguma coisa inserir uma linha sem
    -- passar pelo serviço, ela ainda nasce carregando a
    -- advertência. Não é divergência a corrigir.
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

    -- Coluna gerada que existe SÓ para sustentar o índice único
    -- abaixo. Ela vale coleta_id enquanto a cobrança está viva, e
    -- NULL fora disso — e NULL não colide em índice único, o que
    -- deixa o histórico de tentativas encerradas livre.
    --
    -- É o banco que precisa garantir isto, não o serviço:
    -- consultar antes de escrever não segura duas requisições
    -- simultâneas, e duas abas do comprador clicando em "Pagar"
    -- ao mesmo tempo gerariam duas cobranças aprovadas.
    --
    -- Não é declarada no schema.prisma de propósito: coluna
    -- gerada não aceita escrita, e o Prisma não tenta escrever o
    -- que não conhece.
    coleta_viva         INT GENERATED ALWAYS AS (
        CASE WHEN situacao IN ('aguardando','em_custodia') THEN coleta_id ELSE NULL END
    ) VIRTUAL,

    CONSTRAINT fk_pagamento_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    CONSTRAINT fk_pagamento_comprador FOREIGN KEY (comprador_id) REFERENCES usuario(id) ON DELETE CASCADE,
    CONSTRAINT fk_pagamento_vendedor FOREIGN KEY (vendedor_id) REFERENCES usuario(id) ON DELETE CASCADE,
    UNIQUE KEY uk_pagamento_vivo (coleta_viva),
    INDEX idx_pagamento_coleta (coleta_id),
    INDEX idx_pagamento_comprador (comprador_id),
    INDEX idx_pagamento_situacao (situacao),
    INDEX idx_pagamento_coleta_situacao (coleta_id, situacao)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='PAGAMENTOS SIMULADOS. Nenhum valor real foi movimentado. Ver etapa 8 do processo de compra.';

-- Se a tabela já existia de uma execução anterior a esta revisão,
-- ela pode não ter a coluna gerada nem o índice único.
SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'pagamento' AND COLUMN_NAME = 'coleta_viva');
SET @sql := IF(@ja = 0,
  'ALTER TABLE pagamento ADD COLUMN coleta_viva INT GENERATED ALWAYS AS (CASE WHEN situacao IN (''aguardando'',''em_custodia'') THEN coleta_id ELSE NULL END) VIRTUAL',
  'SELECT ''pagamento.coleta_viva: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @ja := (SELECT COUNT(*) FROM information_schema.STATISTICS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'pagamento' AND INDEX_NAME = 'uk_pagamento_vivo');
SET @sql := IF(@ja = 0,
  'ALTER TABLE pagamento ADD UNIQUE KEY uk_pagamento_vivo (coleta_viva)',
  'SELECT ''uk_pagamento_vivo: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- Amarra a transação ao pagamento, agora que a tabela existe.
SET @ja := (SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'transacao' AND CONSTRAINT_NAME = 'fk_transacao_pagamento');
SET @sql := IF(@ja = 0,
  'ALTER TABLE transacao ADD CONSTRAINT fk_transacao_pagamento FOREIGN KEY (pagamento_id) REFERENCES pagamento(id) ON DELETE SET NULL',
  'SELECT ''fk_transacao_pagamento: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @ja := (SELECT COUNT(*) FROM information_schema.STATISTICS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'transacao' AND INDEX_NAME = 'uk_transacao_pagamento');
SET @sql := IF(@ja = 0,
  'CREATE UNIQUE INDEX uk_transacao_pagamento ON transacao(pagamento_id)',
  'SELECT ''uk_transacao_pagamento: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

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
--
-- Reexecutar este ALTER é inofensivo: ele reescreve a definição
-- para o mesmo valor.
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

-- =============================================================
-- CONFERÊNCIA
--
-- Leia esta saída antes de dar a migração por concluída. Se
-- qualquer linha disser FALTA, a migração não terminou: rode o
-- arquivo de novo.
-- =============================================================

SELECT 'CONFERENCIA DA MIGRATION' AS '';

SELECT 'coleta: preco_frete e frete_sugerido' AS item,
       IF(COUNT(*) = 2, 'ok', CONCAT('FALTA (', COUNT(*), ' de 2)')) AS situacao
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'coleta'
   AND COLUMN_NAME IN ('preco_frete','frete_sugerido')
UNION ALL
SELECT 'transacao: tipo_logistica, frete_absorvido_vendedor, pagamento_id',
       IF(COUNT(*) = 3, 'ok', CONCAT('FALTA (', COUNT(*), ' de 3)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'transacao'
   AND COLUMN_NAME IN ('tipo_logistica','frete_absorvido_vendedor','pagamento_id')
UNION ALL
SELECT 'tabelas pagamento, pagamento_evento, conversa_leitura',
       IF(COUNT(*) = 3, 'ok', CONCAT('FALTA (', COUNT(*), ' de 3)'))
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd
   AND TABLE_NAME IN ('pagamento','pagamento_evento','conversa_leitura')
UNION ALL
SELECT 'uk_pagamento_vivo (impede duas cobrancas vivas)',
       IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'pagamento'
   AND INDEX_NAME = 'uk_pagamento_vivo'
UNION ALL
SELECT 'fk_transacao_pagamento',
       IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.TABLE_CONSTRAINTS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'transacao'
   AND CONSTRAINT_NAME = 'fk_transacao_pagamento'
UNION ALL
SELECT 'uk_transacao_pagamento',
       IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'transacao'
   AND INDEX_NAME = 'uk_transacao_pagamento'
UNION ALL
SELECT 'notificacao.tipo com os 25 valores',
       IF((LENGTH(COLUMN_TYPE) - LENGTH(REPLACE(COLUMN_TYPE, ',', ''))) + 1 = 25,
          'ok',
          CONCAT('FALTA (', (LENGTH(COLUMN_TYPE) - LENGTH(REPLACE(COLUMN_TYPE, ',', ''))) + 1, ' de 25)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'notificacao'
   AND COLUMN_NAME = 'tipo';

-- Coletas terceirizadas que seguem sem preço de frete. Se houver
-- alguma, o comprador delas seria cobrado sem frete: trate antes
-- de liberar o sistema.
SELECT 'coletas terceirizadas ainda sem preco de frete' AS item,
       COUNT(*) AS quantidade
  FROM coleta
 WHERE tipo_logistica = 'terceirizada'
   AND preco_frete IS NULL
   AND status IN ('negociando','agendada','em_transito');
