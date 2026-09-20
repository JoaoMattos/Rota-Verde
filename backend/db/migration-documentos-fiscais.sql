-- =============================================================
-- ROTA VERDE — Migration: documentos fiscais (issue #41)
-- NF-e e MTR emitidos junto com a entrada do pagamento em custódia
-- Data: 2026-09-18
-- MySQL 5.7 compatível
--
-- ATENÇÃO A QUEM LÊ ESTES DADOS: a tabela `documento` registra
-- documentos SIMULADOS. Nenhuma linha dela é NF-e autorizada pela
-- SEFAZ nem MTR registrado na FEAM. O conteúdo gravado tem a
-- FORMA de um documento fiscal e não tem o VALOR de um: não serve
-- para acobertar operação, não serve para transitar com carga e
-- não substitui manifesto de transporte de resíduo.
--
-- Por que não é real, apurado em fonte oficial:
--
--   NF-e — a SEFAZ exige, INCLUSIVE EM HOMOLOGAÇÃO, certificado
--          digital ICP-Brasil A1 com o CNPJ do emitente, usado
--          duas vezes: para assinar o XML (XMLDSig) e para o
--          handshake TLS mútuo com o webservice. Homologação NÃO
--          é sandbox. Este projeto não tem certificado.
--   MTR  — Minas Gerais usa sistema próprio, o MTR-MG da FEAM
--          (DN COPAM 232/2019), e não o SINIR. O webservice REST
--          de homologação dispensa certificado, mas exige
--          credencial (CNPJ + CPF + senha) de conta cadastrada, e
--          que gerador, transportador e destinador já estejam
--          cadastrados lá. Este projeto não tem credencial.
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
-- RODE ANTES: migration-fluxo-compra-completo.sql.
-- A tabela `documento` referencia `pagamento(id)`, que nasce lá.
-- A segunda linha da saída avisa se essa dependência não estiver
-- satisfeita.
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

-- -------------------------------------------------------------
-- REGRA DESTE ARQUIVO: NENHUM SELECT DE TOPO LÊ information_schema
--
-- Toda consulta ao catálogo entra como subconsulta de
-- `SET @x := (SELECT ... FROM information_schema....)`, e a saída
-- legível monta-se depois, lendo só as variáveis.
--
-- Não é estilo. É o que faz o arquivo rodar no phpMyAdmin.
--
-- Descoberto em 19/09/2026, importando isto no cPanel da HostGator:
-- ao ver um SELECT de topo apontando para information_schema, o
-- phpMyAdmin troca o contexto da conexão para aquele banco. Na
-- instrução seguinte ele emite `USE information_schema`, e o usuário
-- efêmero do cPanel não tem permissão lá:
--
--     #1044 - Acesso negado para o usuário 'cpses_...'@'localhost'
--             ao banco de dados 'information_schema'
--
-- A importação morre na primeira guarda. Subconsulta dentro de SET
-- não dispara a troca — é o que a migration do fluxo de compra já
-- fazia, e por isso ela passou.
--
-- É também a explicação do defeito de 15/09, quando a conferência
-- disse FALTA para tabela que existia: era o mesmo desvio de
-- contexto, só que no fim do arquivo, depois de o DDL já ter rodado.
-- -------------------------------------------------------------

SET NAMES utf8mb4;

-- -------------------------------------------------------------
-- O nome do banco é capturado AQUI, uma vez só, e não consultado
-- com DATABASE() a cada passo.
--
-- Motivo, descoberto ao rodar isto de verdade em 15/09/2026: o
-- phpMyAdmin troca o contexto da conexão para `information_schema`
-- quando a consulta aponta para lá. A partir daquele ponto
-- DATABASE() deixa de valer o banco escolhido, as guardas passam
-- a dizer "não existe" para coluna que existe, e a segunda
-- execução tentaria criar tudo de novo — quebrando exatamente a
-- idempotência que este arquivo promete.
--
-- Esta linha não consulta tabela nenhuma, então roda no contexto
-- certo.
-- -------------------------------------------------------------
SET @bd := DATABASE();

-- Primeira coisa que aparece na saída: em qual banco isto vai mexer.
-- Confira antes de ler o resto. Se disser que não há banco escolhido,
-- pare aqui — o que vem depois vai falhar com #1046 de qualquer jeito.
SELECT CONCAT('Aplicando no banco: ',
              IFNULL(@bd, '>>> NENHUM BANCO SELECIONADO — PARE <<<')) AS passo;
-- Segunda coisa: a dependência. Sem a tabela `pagamento`, a FK
-- fk_documento_pagamento não tem como ser criada, e o módulo de
-- documentos não tem o que observar para emitir.

SET @c1 := (SELECT IF(COUNT(*) > 0,
          'Dependencia ok: tabela pagamento existe',
          '>>> FALTA RODAR migration-fluxo-compra-completo.sql ANTES — PARE <<<') 
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'pagamento');

SELECT @c1 AS item, '' AS situacao;

-- =============================================================
-- BLOCO 1: Campos fiscais da empresa
--
-- São os três mínimos que a NF-e exige do emitente e do
-- destinatário, e que hoje faltam no cadastro:
--
--   inscricao_estadual — a SEFAZ não aceita emitente sem ela
--                        (ou sem o literal 'ISENTO');
--   codigo_ibge        — a tag cMun é o código IBGE de 7
--                        posições do município. Ela não aceita o
--                        nome da cidade, e `empresa.cidade` é só
--                        o nome;
--   crt                — Código de Regime Tributário: 1 Simples
--                        Nacional, 2 Simples com excesso de
--                        sublimite, 3 Regime Normal.
--
-- Entram NULL e SEM tela que os preencha. Nenhum cadastro do
-- sistema pede esses dados hoje, e criar essa tela está fora
-- desta entrega. Enquanto estiverem vazios, a emissão os reporta
-- em `documento.pendencias` em vez de chutar valor — documento
-- fiscal com dado inventado é pior do que documento não emitido.
-- =============================================================

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'empresa' AND COLUMN_NAME = 'inscricao_estadual');
SET @sql := IF(@ja = 0,
  'ALTER TABLE empresa ADD COLUMN inscricao_estadual VARCHAR(20) NULL AFTER estado',
  'SELECT ''empresa.inscricao_estadual: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'empresa' AND COLUMN_NAME = 'codigo_ibge');
SET @sql := IF(@ja = 0,
  'ALTER TABLE empresa ADD COLUMN codigo_ibge VARCHAR(7) NULL AFTER inscricao_estadual',
  'SELECT ''empresa.codigo_ibge: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'empresa' AND COLUMN_NAME = 'crt');
SET @sql := IF(@ja = 0,
  'ALTER TABLE empresa ADD COLUMN crt VARCHAR(1) NULL AFTER codigo_ibge',
  'SELECT ''empresa.crt: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- =============================================================
-- BLOCO 2: Documento (issue #41) — SIMULADO
--
-- Tabela nova, e não colunas na coleta ou na transacao, por
-- quatro motivos:
--   1. são DOIS documentos por compra, de órgãos diferentes, com
--      resultados independentes — a NF-e pode sair e o MTR não;
--   2. emissão tem tentativas, e uma linha por tentativa preserva
--      o histórico que um conjunto de colunas sobrescreveria;
--   3. o conteúdo é um XML inteiro, que não tem o que fazer ao
--      lado das colunas de negócio da coleta;
--   4. `situacao` precisa de trilha própria (bloco 3), e trilha
--      de estado pede a entidade separada.
-- =============================================================

CREATE TABLE IF NOT EXISTS documento (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    coleta_id       INTEGER NOT NULL,

    -- O pagamento que disparou a emissão. NULL porque a reemissão
    -- manual não nasce de um pagamento novo, e porque a FK é SET
    -- NULL: perder o pagamento não pode apagar o documento que já
    -- foi mostrado a alguém.
    pagamento_id    INTEGER NULL,

    -- Guardado solto, SEM foreign key, de propósito. A transacao é
    -- o registro de comissão e nasce no fechamento; o documento
    -- pode nascer antes dela e não pode depender dessa ordem. Sem
    -- relação declarada aqui também não há relação no
    -- schema.prisma, e os dois arquivos continuam concordando.
    transacao_id    INTEGER NULL,

    tipo            ENUM('nfe','mtr') NOT NULL,
    situacao        ENUM('pendente','emitido','rejeitado','falhou','cancelado') NOT NULL DEFAULT 'pendente',
    ambiente        ENUM('simulado','homologacao','producao') NOT NULL DEFAULT 'simulado',

    -- A ordem destas três colunas segue a do schema.prisma de
    -- propósito. Os dois arquivos são mantidos à mão e conferidos
    -- a olho, e coluna fora de ordem é a divergência que mais
    -- facilmente passa despercebida numa revisão.
    --
    -- Os DEFAULT de `provedor` e `aviso` existem SÓ no banco, de
    -- propósito: no schema.prisma os dois campos são obrigatórios
    -- e sem default, porque o valor tem de vir do provedor ligado,
    -- e não de uma constante. O default aqui é a última linha de
    -- defesa — se algum dia alguma coisa inserir uma linha sem
    -- passar pelo serviço, ela ainda nasce carregando a
    -- advertência. Não é divergência a corrigir.
    provedor        VARCHAR(40) NOT NULL DEFAULT 'simulado',

    -- Marca de simulação gravada no dado, não só no código.
    -- DEFAULT 1 para que uma linha só possa afirmar emissão real
    -- se alguém escrever 0 de propósito — coisa que nenhum código
    -- faz enquanto não houver certificado A1 nem credencial FEAM.
    simulado        TINYINT(1) NOT NULL DEFAULT 1,

    -- Ver o comentário de `provedor`, acima, sobre este DEFAULT.
    aviso           VARCHAR(160) NOT NULL DEFAULT 'DOCUMENTO SIMULADO - NAO E DOCUMENTO FISCAL VALIDO - NENHUM ORGAO FOI CONSULTADO',

    numero          VARCHAR(20) NULL,
    serie           VARCHAR(5) NULL,
    chave_acesso    VARCHAR(44) NULL COMMENT 'Chave de 44 posicoes de NF-e SIMULADA: nao existe no portal da SEFAZ',
    codigo_barras   VARCHAR(40) NULL COMMENT 'Codigo de 34 posicoes de MTR SIMULADO: nao existe no MTR-MG da FEAM',
    protocolo       VARCHAR(40) NULL COMMENT 'Protocolo ficticio; sem protocolo real o DANFE nao vale para transitar',

    -- LONGTEXT porque um XML de NF-e com vários itens passa
    -- folgado dos 64 KB do TEXT.
    conteudo        LONGTEXT NULL,
    content_type    VARCHAR(60) NULL,

    -- Cópia do total em reais, congelada. Não substitui o cálculo
    -- em centavos de api/src/comum/calculo-financeiro.ts: serve
    -- para conferir, muito depois, que o documento e o pagamento
    -- contam a mesma história.
    valor_total     DECIMAL(12,2) NULL,

    -- O que faltou nos dados e foi preenchido com marcador. Fica
    -- no banco, e não só no log, porque a tela mostra essa lista
    -- ao usuário: documento emitido com pendência é documento que
    -- alguém precisa olhar.
    pendencias      JSON NULL,

    motivo_recusa   VARCHAR(255) NULL,
    tentativa       INT NOT NULL DEFAULT 1,

    emitido_em      DATETIME NULL,
    criado_em       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    atualizado_em   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    -- Coluna gerada que existe SÓ para sustentar o índice único
    -- abaixo. Ela vale "<coleta>-<tipo>" enquanto o documento
    -- daquele tipo está vivo, e NULL fora disso — e NULL não
    -- colide em índice único, o que deixa o histórico de
    -- tentativas encerradas livre.
    --
    -- É o banco que precisa garantir isto, não o serviço:
    -- consultar antes de escrever não segura duas requisições
    -- simultâneas, e um retry da confirmação do pagamento
    -- chegando junto com a chamada original emitiria a mesma
    -- NF-e duas vezes.
    --
    -- Não é declarada no schema.prisma de propósito: coluna
    -- gerada não aceita escrita, e o Prisma não tenta escrever o
    -- que não conhece.
    documento_vivo  VARCHAR(20) GENERATED ALWAYS AS (
        CASE WHEN situacao IN ('pendente','emitido') THEN CONCAT(coleta_id,'-',tipo) ELSE NULL END
    ) VIRTUAL,

    CONSTRAINT fk_documento_coleta FOREIGN KEY (coleta_id) REFERENCES coleta(id) ON DELETE CASCADE,
    UNIQUE KEY uk_documento_vivo (documento_vivo),
    INDEX idx_documento_coleta (coleta_id),
    INDEX idx_documento_situacao (situacao),
    INDEX idx_documento_tipo (tipo)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='DOCUMENTOS SIMULADOS. Nenhuma linha e NF-e autorizada nem MTR registrado. Ver issue #41.';

-- A FK para pagamento fica FORA do CREATE TABLE de propósito: se
-- `pagamento` não existir, o CREATE inteiro falharia e nada seria
-- criado. Assim a tabela nasce mesmo nesse caso, e o que falta
-- aparece nomeado na conferência do fim.
SET @ja := (SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'documento' AND CONSTRAINT_NAME = 'fk_documento_pagamento');
SET @sql := IF(@ja = 0,
  'ALTER TABLE documento ADD CONSTRAINT fk_documento_pagamento FOREIGN KEY (pagamento_id) REFERENCES pagamento(id) ON DELETE SET NULL',
  'SELECT ''fk_documento_pagamento: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- Se a tabela já existia de uma execução anterior a esta revisão,
-- ela pode não ter a coluna gerada nem o índice único.
SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'documento' AND COLUMN_NAME = 'documento_vivo');
SET @sql := IF(@ja = 0,
  'ALTER TABLE documento ADD COLUMN documento_vivo VARCHAR(20) GENERATED ALWAYS AS (CASE WHEN situacao IN (''pendente'',''emitido'') THEN CONCAT(coleta_id,''-'',tipo) ELSE NULL END) VIRTUAL',
  'SELECT ''documento.documento_vivo: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @ja := (SELECT COUNT(*) FROM information_schema.STATISTICS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'documento' AND INDEX_NAME = 'uk_documento_vivo');
SET @sql := IF(@ja = 0,
  'ALTER TABLE documento ADD UNIQUE KEY uk_documento_vivo (documento_vivo)',
  'SELECT ''uk_documento_vivo: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- =============================================================
-- BLOCO 3: Trilha de estados do documento
--
-- A pergunta que alguém vai fazer sobre um documento é "por que
-- este aqui não saiu?", e essa resposta só existe se cada
-- transição ficar gravada. Vale o mesmo motivo de
-- `pagamento_evento`: log_auditoria está no schema e nenhuma
-- linha do código escreve nele. Cada evento repete a marca
-- `simulado`, de modo que ler o histórico já diga que nada foi
-- real.
--
-- `ator` é VARCHAR(20) e NÃO um ENUM novo, e a razão é de
-- domínio, não de preguiça: o ator de um documento inclui
-- 'orgao' — a SEFAZ ou a FEAM respondendo —, que não existe e não
-- faz sentido em AtorPagamento. Criar um `ator_documento` quase
-- igual ao de pagamento, diferindo por um valor, duplicaria o
-- mesmo conceito em dois lugares que passariam a precisar ser
-- mantidos em sincronia na mão.
-- =============================================================

CREATE TABLE IF NOT EXISTS documento_evento (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    documento_id  INTEGER NOT NULL,
    de            VARCHAR(20) NULL COMMENT 'Nulo no primeiro evento, quando nao havia estado anterior',
    para          ENUM('pendente','emitido','rejeitado','falhou','cancelado') NOT NULL,
    ator          VARCHAR(20) NOT NULL COMMENT 'comprador, vendedor, sistema, provedor ou orgao',
    ator_id       INTEGER NULL,
    simulado      TINYINT(1) NOT NULL DEFAULT 1,
    detalhe       VARCHAR(255) NULL,
    criado_em     DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_documento_evento_documento FOREIGN KEY (documento_id) REFERENCES documento(id) ON DELETE CASCADE,
    INDEX idx_documento_evento_documento (documento_id, criado_em)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
  COMMENT='Trilha de estados de DOCUMENTOS SIMULADOS.';

-- =============================================================
-- BLOCO 4: Novos tipos de notificação
--
-- Obrigatório: criarNotificacao grava o tipo direto, e um valor
-- fora do ENUM estoura no INSERT.
--
-- >>> LEIA ISTO ANTES DE MEXER NA LISTA ABAIXO <<<
--
-- O MySQL NÃO guarda o texto do ENUM em cada linha: guarda o
-- ÍNDICE NUMÉRICO da posição do valor na lista. 'nova_coleta' é
-- gravado como 1, 'coleta_agendada' como 2, e assim por diante.
--
-- A consequência é que a lista abaixo é a CHAVE DE LEITURA de
-- todas as notificações que já estão no banco. Inserir um valor
-- no meio, remover um valor, ou trocar dois de lugar REESCREVE
-- silenciosamente o significado de tudo que já foi gravado: a
-- linha que dizia 'pagamento_confirmado' passa a dizer outra
-- coisa. Sem erro, sem aviso, e sem como descobrir depois qual
-- era a verdade.
--
-- Por isso esta lista repete INTEIRA a ordem vigente, copiada de
-- migration-fluxo-compra-completo.sql, e os dois valores novos
-- entram NO FIM. Ao acrescentar o próximo valor algum dia: copie
-- esta lista inteira, acrescente no fim, e não reordene nada.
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
    'pagamento_estornado',
    -- Daqui para baixo, o que esta migration acrescenta.
    'documento_emitido',
    'documento_falhou'
) NOT NULL;

-- =============================================================
-- CONFERÊNCIA
--
-- Leia esta saída antes de dar a migração por concluída. Se
-- qualquer linha disser FALTA, a migração não terminou: rode o
-- arquivo de novo.
-- =============================================================

SELECT 'CONFERENCIA DA MIGRATION' AS '';
SET @c2 := (SELECT IF(COUNT(*) = 3, 'ok', CONCAT('FALTA (', COUNT(*), ' de 3)')) 
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'empresa'
   AND COLUMN_NAME IN ('inscricao_estadual','codigo_ibge','crt'));

SET @c3 := (SELECT IF(COUNT(*) = 2, 'ok', CONCAT('FALTA (', COUNT(*), ' de 2)'))
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd
   AND TABLE_NAME IN ('documento','documento_evento'));

SET @c4 := (SELECT IF(COUNT(*) = 24, 'ok', CONCAT('FALTA (', COUNT(*), ' de 24)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'documento'
   AND COLUMN_NAME IN ('id','coleta_id','pagamento_id','transacao_id','tipo',
                       'situacao','ambiente','provedor','simulado','aviso',
                       'numero','serie','chave_acesso','codigo_barras','protocolo',
                       'conteudo','content_type','valor_total','pendencias',
                       'motivo_recusa','tentativa','emitido_em','criado_em','atualizado_em'));

SET @c5 := (SELECT IF(COUNT(*) = 9, 'ok', CONCAT('FALTA (', COUNT(*), ' de 9)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'documento_evento'
   AND COLUMN_NAME IN ('id','documento_id','de','para','ator','ator_id',
                       'simulado','detalhe','criado_em'));

SET @c6 := (SELECT IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'documento'
   AND COLUMN_NAME = 'documento_vivo');

SET @c7 := (SELECT IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'documento'
   AND INDEX_NAME = 'uk_documento_vivo');

SET @c8 := (SELECT IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.TABLE_CONSTRAINTS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'documento'
   AND CONSTRAINT_NAME = 'fk_documento_coleta');

SET @c9 := (SELECT IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.TABLE_CONSTRAINTS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'documento'
   AND CONSTRAINT_NAME = 'fk_documento_pagamento');

SET @c10 := (SELECT IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.TABLE_CONSTRAINTS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'documento_evento'
   AND CONSTRAINT_NAME = 'fk_documento_evento_documento');

SET @c11 := (SELECT IF(COUNT(DISTINCT INDEX_NAME) = 3, 'ok', CONCAT('FALTA (', COUNT(DISTINCT INDEX_NAME), ' de 3)'))
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'documento'
   AND INDEX_NAME IN ('idx_documento_coleta','idx_documento_situacao','idx_documento_tipo'));

SET @c12 := (SELECT IF((LENGTH(COLUMN_TYPE) - LENGTH(REPLACE(COLUMN_TYPE, ',', ''))) + 1 = 27,
          'ok',
          CONCAT('FALTA (', (LENGTH(COLUMN_TYPE) - LENGTH(REPLACE(COLUMN_TYPE, ',', ''))) + 1, ' de 27)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'notificacao'
   AND COLUMN_NAME = 'tipo');

-- Não basta contar 27: os dois novos têm de estar NO FIM. Se esta
-- linha disser FALTA e a de cima disser ok, alguém reordenou o
-- ENUM e as notificações já gravadas estão com o sentido trocado.

SET @c13 := (SELECT IF(RIGHT(COLUMN_TYPE, 61) = '''pagamento_estornado'',''documento_emitido'',''documento_falhou'')',
          'ok', 'FALTA (confira a ORDEM da lista antes de mexer)')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'notificacao'
   AND COLUMN_NAME = 'tipo');

SELECT 'empresa: inscricao_estadual, codigo_ibge, crt' AS item, @c2 AS situacao
UNION ALL
SELECT 'tabelas documento, documento_evento' AS item, @c3 AS situacao
UNION ALL
SELECT 'documento: as 24 colunas do schema.prisma' AS item, @c4 AS situacao
UNION ALL
SELECT 'documento_evento: as 9 colunas do schema.prisma' AS item, @c5 AS situacao
UNION ALL
SELECT 'documento.documento_vivo (coluna gerada, so no banco)' AS item, @c6 AS situacao
UNION ALL
SELECT 'uk_documento_vivo (impede duas emissoes vivas do mesmo tipo)' AS item, @c7 AS situacao
UNION ALL
SELECT 'fk_documento_coleta' AS item, @c8 AS situacao
UNION ALL
SELECT 'fk_documento_pagamento (exige a migration do fluxo de compra)' AS item, @c9 AS situacao
UNION ALL
SELECT 'fk_documento_evento_documento' AS item, @c10 AS situacao
UNION ALL
SELECT 'indices idx_documento_coleta, idx_documento_situacao, idx_documento_tipo' AS item, @c11 AS situacao
UNION ALL
SELECT 'notificacao.tipo com os 27 valores' AS item, @c12 AS situacao
UNION ALL
SELECT 'notificacao.tipo: documento_emitido e documento_falhou NO FIM' AS item, @c13 AS situacao;

-- Documentos que nasceram sem marca de simulação. Tem de dar
-- zero: enquanto não houver certificado A1 nem credencial FEAM,
-- nenhuma linha pode afirmar emissão real.
SELECT 'documentos gravados como NAO simulados' AS item,
       COUNT(*) AS quantidade
  FROM documento
 WHERE simulado = 0;
