-- =============================================================
-- ROTA VERDE — Migration: chat com mais funções (issue #40)
-- Mensagem de sistema, anexo de imagem e índice do delta
-- Data: 2026-09-19
-- MySQL 5.7 compatível
--
-- O que esta migration faz na tabela `mensagem`:
--
--   1. acrescenta `tipo` e `evento`, para que o fluxo da compra
--      escreva na conversa (pagamento confirmado, transporte
--      contratado, entrega confirmada...);
--   2. acrescenta `anexo_tipo`, `anexo_nome` e `anexo_conteudo`,
--      para a imagem anexada;
--   3. AFROUXA `remetente_id` e `texto` de NOT NULL para NULL;
--   4. RECRIA a foreign key de `remetente_id` com ON DELETE SET
--      NULL no lugar de ON DELETE CASCADE;
--   5. cria o índice `idx_mensagem_coleta_id`, que sustenta a
--      consulta de delta do polling.
--
-- O ANEXO VAI COMO DATA URL DENTRO DA LINHA, e isso é um
-- compromisso conhecido, não um desenho:
--
--   este projeto não tem armazenamento de arquivo. Não há Multer,
--   não há bucket, não há disco — criar isso é a issue #3, que
--   segue ABERTA. O precedente já existe e é da mesma casa: a
--   evidência fotográfica da entrega é gravada assim, com limite
--   de 2 MB e redimensionamento no cliente antes do envio.
--
--   O preço: a imagem viaja dentro do JSON da conversa, não tem
--   cache de navegador, não tem URL para compartilhar e engorda
--   toda consulta que traga a coluna. Quando a issue #3 sair,
--   estas três colunas viram caminho de arquivo e o conteúdo sai
--   do banco.
--
-- O QUE ESTA MIGRATION NÃO FAZ, de propósito:
--
--   não mexe em `mensagem.lida` nem em `mensagem.lida_em`. As
--   duas são colunas MORTAS — nenhuma linha do código escreve
--   nelas — e continuam mortas depois desta entrega. O recibo de
--   leitura da issue #40 sai de `conversa_leitura`, que já
--   existe, já funciona e sabe responder "lida por quem" numa
--   coleta que pode ter três partes. Um booleano único por
--   mensagem não sabe.
--
--   Também não as REMOVE: DROP COLUMN perde dado e não volta
--   atrás, e isso não se mistura com uma entrega de
--   funcionalidade.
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
-- RODE ANTES: rota-verde-mysql.sql, que cria a tabela
-- `mensagem`. A segunda linha da saída avisa se essa dependência
-- não estiver satisfeita.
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
-- Segunda coisa: a dependência. Sem a tabela `mensagem` não há o
-- que alterar, e todos os ALTER abaixo falhariam um a um.

SET @c1 := (SELECT IF(COUNT(*) > 0,
          'Dependencia ok: tabela mensagem existe',
          '>>> FALTA RODAR rota-verde-mysql.sql ANTES — PARE <<<') 
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem');

SELECT @c1 AS item, '' AS situacao;

-- =============================================================
-- BLOCO 1: Mensagem de sistema (tipo e evento)
--
-- ENUMS NOVOS, não valores acrescentados a enum existente. A
-- diferença importa: o MySQL guarda o ÍNDICE NUMÉRICO da posição
-- do valor na lista, nunca o texto. Mexer na ordem de um enum que
-- já tem linhas gravadas reescreve silenciosamente o significado
-- delas. Como estas duas colunas estão nascendo agora, não há
-- linha para remapear e a ordem abaixo é livre.
--
-- >>> A PARTIR DA PRIMEIRA EXECUÇÃO DESTE ARQUIVO isso deixa de
--     valer. Daí em diante, valor novo entra NO FIM da lista e
--     nada se reordena.
--
-- `tipo` nasce NOT NULL DEFAULT 'usuario': toda mensagem que já
-- está no banco foi escrita por uma pessoa, então o default
-- carimba a verdade nas linhas antigas sem precisar de UPDATE.
--
-- A lista de `evento` é curta de propósito. Ela não é o conjunto
-- dos eventos imagináveis: é o conjunto dos que o código de hoje
-- consegue disparar, conferido serviço por serviço. Ficou de fora
-- um `transporte_a_caminho` — o status `em_transito` existe no
-- enum da coleta e é LIDO em três lugares, mas nenhuma linha do
-- código o ESCREVE. Valor de enum que nada dispara é promessa de
-- tela que nunca acende.
-- =============================================================

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'tipo');
SET @sql := IF(@ja = 0,
  'ALTER TABLE mensagem ADD COLUMN tipo ENUM(''usuario'',''sistema'') NOT NULL DEFAULT ''usuario'' AFTER remetente_id',
  'SELECT ''mensagem.tipo: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'evento');
SET @sql := IF(@ja = 0,
  'ALTER TABLE mensagem ADD COLUMN evento ENUM(''compra_aceita'',''pagamento_confirmado'',''transporte_contratado'',''documentos_emitidos'',''entrega_confirmada'',''compra_cancelada'',''transporte_a_caminho'') NULL AFTER tipo',
  'SELECT ''mensagem.evento: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- =============================================================
-- BLOCO 2: Anexo de imagem
--
-- LONGTEXT em `anexo_conteudo` porque uma data URL é base64: o
-- arquivo cresce cerca de 4/3 ao ser codificado, e o teto de 2 MB
-- que o cliente aplica à imagem vira perto de 2,8 MB de texto —
-- muito além dos 64 KB de um TEXT comum.
--
-- `anexo_tipo` guarda o media type ('image/jpeg', 'image/png') e
-- não a extensão; `anexo_nome` guarda o nome original do arquivo,
-- só para exibição e download.
-- =============================================================

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'anexo_tipo');
SET @sql := IF(@ja = 0,
  'ALTER TABLE mensagem ADD COLUMN anexo_tipo VARCHAR(60) NULL COMMENT ''Media type do anexo, ex. image/jpeg'' AFTER texto',
  'SELECT ''mensagem.anexo_tipo: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'anexo_nome');
SET @sql := IF(@ja = 0,
  'ALTER TABLE mensagem ADD COLUMN anexo_nome VARCHAR(200) NULL COMMENT ''Nome original do arquivo, so para exibicao'' AFTER anexo_tipo',
  'SELECT ''mensagem.anexo_nome: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'anexo_conteudo');
SET @sql := IF(@ja = 0,
  'ALTER TABLE mensagem ADD COLUMN anexo_conteudo LONGTEXT NULL COMMENT ''Data URL base64. Compromisso conhecido: ver issue #3'' AFTER anexo_nome',
  'SELECT ''mensagem.anexo_conteudo: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- =============================================================
-- BLOCO 3: A foreign key de remetente_id
--
-- LEIA ESTE BLOCO ANTES DE RODAR. É o único passo desta migration
-- que desfaz algo que já existe.
--
-- Hoje a FK é ON DELETE CASCADE: apagar um usuário apaga AS
-- MENSAGENS DELE. Numa conversa de duas ou três partes isso
-- arranca metade do combinado — preço, horário, endereço — das
-- outras pessoas, que não pediram nada e não são avisadas. O
-- histórico da conversa não é do remetente sozinho; é das partes.
--
-- Por isso a FK passa a ON DELETE SET NULL: a linha fica, o autor
-- some, e a tela mostra a mensagem como de usuário removido.
--
-- A troca exige DERRUBAR e RECRIAR a constraint, e é aí que mora
-- o risco:
--
--   * o nome da constraint é DESCOBERTO em information_schema, e
--     não chutado. No dump original ela se chama
--     `fk_mensagem_remetente`, mas um banco que tenha sido criado
--     por outro caminho pode tê-la com nome gerado pelo MySQL
--     (`mensagem_ibfk_2`). Derrubar pelo nome errado falha; pior,
--     recriar sem ter derrubado deixa DUAS FKs na mesma coluna, e
--     a mais restritiva vence — o CASCADE continuaria valendo sem
--     ninguém perceber;
--
--   * entre o DROP e o ADD existe uma janela em que a coluna está
--     sem integridade referencial. Numa base pequena isso dura
--     milissegundos, mas é motivo para rodar esta migration fora
--     do horário de uso;
--
--   * o ADD falha se alguma linha de `mensagem` apontar para
--     usuário inexistente. Com a FK antiga valendo isso não
--     deveria existir; se acontecer, a conferência do fim acusa a
--     FK como FALTA e o dado órfão precisa ser resolvido à mão.
--
-- A ordem aqui é deliberada: derrubar a FK, afrouxar a coluna,
-- recriar a FK. ON DELETE SET NULL é incompatível com coluna NOT
-- NULL, então a FK nova só pode nascer depois do ALTER do bloco 4.
-- =============================================================

-- Nome atual da FK que sai de mensagem.remetente_id, qualquer que
-- seja ele. LIMIT 1 porque a coluna é uma só e a FK é simples.
SET @fk := (SELECT CONSTRAINT_NAME
              FROM information_schema.KEY_COLUMN_USAGE
             WHERE TABLE_SCHEMA = @bd
               AND TABLE_NAME = 'mensagem'
               AND COLUMN_NAME = 'remetente_id'
               AND REFERENCED_TABLE_NAME IS NOT NULL
             LIMIT 1);

-- A regra de exclusão que ela tem hoje. Se já for SET NULL, a
-- migration já rodou antes e não há nada a desfazer.
SET @regra := (SELECT DELETE_RULE
                 FROM information_schema.REFERENTIAL_CONSTRAINTS
                WHERE CONSTRAINT_SCHEMA = @bd
                  AND TABLE_NAME = 'mensagem'
                  AND CONSTRAINT_NAME = @fk);

SELECT CONCAT('FK atual de mensagem.remetente_id: ',
              IFNULL(@fk, '(nenhuma)'),
              ' com ON DELETE ',
              IFNULL(@regra, '(nao se aplica)')) AS passo;

SET @sql := IF(@fk IS NOT NULL AND @regra <> 'SET NULL',
  CONCAT('ALTER TABLE mensagem DROP FOREIGN KEY ', @fk),
  'SELECT ''FK de remetente_id: nada a derrubar'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- =============================================================
-- BLOCO 4: Afrouxar remetente_id e texto para NULL
--
-- Os dois são ALTER de NOT NULL para NULL, que é a direção segura:
-- ele afrouxa a regra e nenhuma linha já gravada vira inválida. O
-- caminho inverso é que seria perigoso, porque exigiria que todas
-- as linhas já estivessem preenchidas.
--
--   remetente_id — mensagem de SISTEMA não tem remetente humano. A
--                  coleta que expira não tem ator, e gravar o
--                  comprador ali seria afirmar que ele escreveu
--                  uma frase que ele não escreveu.
--   texto        — mensagem que é só imagem, sem legenda, não tem
--                  texto. Quem lê precisa tratar os dois nulos:
--                  texto vazio com anexo cheio é mensagem válida.
--
-- O tipo é repetido inteiro no MODIFY porque o MySQL não tem um
-- "só mude a nulidade": MODIFY COLUMN redefine a coluna, e
-- qualquer atributo omitido seria perdido.
-- =============================================================

SET @nulo := (SELECT IS_NULLABLE FROM information_schema.COLUMNS
               WHERE TABLE_SCHEMA = @bd
                 AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'remetente_id');
SET @sql := IF(@nulo = 'NO',
  'ALTER TABLE mensagem MODIFY COLUMN remetente_id INTEGER NULL',
  'SELECT ''mensagem.remetente_id: ja aceitava NULL'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

SET @nulo := (SELECT IS_NULLABLE FROM information_schema.COLUMNS
               WHERE TABLE_SCHEMA = @bd
                 AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'texto');
SET @sql := IF(@nulo = 'NO',
  'ALTER TABLE mensagem MODIFY COLUMN texto TEXT NULL',
  'SELECT ''mensagem.texto: ja aceitava NULL'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- -------------------------------------------------------------
-- Agora sim a FK volta, com SET NULL.
--
-- @fk é RECALCULADO aqui de propósito. Se o bloco 3 derrubou a
-- constraint, ele volta NULL e a FK nova é criada; se o bloco 3
-- pulou o DROP porque a regra já era SET NULL, ele continua
-- preenchido e este passo não faz nada. É essa releitura que
-- impede a criação de uma segunda FK na mesma coluna.
-- -------------------------------------------------------------
SET @fk := (SELECT CONSTRAINT_NAME
              FROM information_schema.KEY_COLUMN_USAGE
             WHERE TABLE_SCHEMA = @bd
               AND TABLE_NAME = 'mensagem'
               AND COLUMN_NAME = 'remetente_id'
               AND REFERENCED_TABLE_NAME IS NOT NULL
             LIMIT 1);
SET @sql := IF(@fk IS NULL,
  'ALTER TABLE mensagem ADD CONSTRAINT fk_mensagem_remetente FOREIGN KEY (remetente_id) REFERENCES usuario(id) ON DELETE SET NULL',
  'SELECT ''fk_mensagem_remetente: ja esta como SET NULL'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- =============================================================
-- BLOCO 5: Índice da consulta de delta
--
-- O "aparece sem recarregar" desta entrega é POLLING, não
-- WebSocket: a tela pergunta de tempos em tempos "o que entrou
-- nesta coleta depois do id N". Essa pergunta roda muitas vezes
-- por conversa aberta, e sem índice ela varre a tabela inteira.
--
-- Por (coleta_id, id) e não por (coleta_id, criado_em): criado_em
-- é DATETIME(0), com resolução de um segundo, e duas mensagens
-- gravadas no mesmo segundo fariam o corte perder uma delas. O id
-- é estritamente crescente e não tem esse empate.
--
-- O índice idx_mensagem_coleta_criado continua existindo e
-- continua servindo à leitura da conversa em ordem cronológica.
-- =============================================================

SET @ja := (SELECT COUNT(*) FROM information_schema.STATISTICS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'mensagem' AND INDEX_NAME = 'idx_mensagem_coleta_id');
SET @sql := IF(@ja = 0,
  'CREATE INDEX idx_mensagem_coleta_id ON mensagem(coleta_id, id)',
  'SELECT ''idx_mensagem_coleta_id: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- =============================================================
-- CONFERÊNCIA
--
-- Leia esta saída antes de dar a migração por concluída. Se
-- qualquer linha disser FALTA, a migração não terminou: rode o
-- arquivo de novo.
-- =============================================================

SELECT 'CONFERENCIA DA MIGRATION' AS '';
SET @c2 := (SELECT IF(COUNT(*) = 5, 'ok', CONCAT('FALTA (', COUNT(*), ' de 5)')) 
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem'
   AND COLUMN_NAME IN ('tipo','evento','anexo_tipo','anexo_nome','anexo_conteudo'));

-- Não basta a coluna existir: a LISTA e a ORDEM dos valores são a
-- chave de leitura de tudo que for gravado nela daqui para a
-- frente, porque o MySQL guarda o índice numérico.

SET @c3 := (SELECT IF(LOWER(COLUMN_TYPE) = 'enum(''usuario'',''sistema'')',
          'ok', CONCAT('FALTA (esta: ', COLUMN_TYPE, ')'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'tipo');

SET @c4 := (SELECT IF(IS_NULLABLE = 'NO' AND COLUMN_DEFAULT = 'usuario', 'ok', 'FALTA')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'tipo');

SET @c5 := (SELECT IF(LOWER(COLUMN_TYPE) = 'enum(''compra_aceita'',''pagamento_confirmado'',''transporte_contratado'',''documentos_emitidos'',''entrega_confirmada'',''compra_cancelada'',''transporte_a_caminho'')',
          'ok', CONCAT('FALTA (esta: ', COLUMN_TYPE, ')'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'evento');

SET @c6 := (SELECT IF(LOWER(DATA_TYPE) = 'longtext', 'ok', CONCAT('FALTA (esta: ', DATA_TYPE, ')'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'anexo_conteudo');

SET @c7 := (SELECT IF(IS_NULLABLE = 'YES', 'ok', 'FALTA')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'remetente_id');

SET @c8 := (SELECT IF(IS_NULLABLE = 'YES', 'ok', 'FALTA')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem' AND COLUMN_NAME = 'texto');

-- Uma FK só. Duas na mesma coluna e a mais restritiva vence: o
-- CASCADE voltaria a valer sem aparecer em lugar nenhum.

SET @c9 := (SELECT IF(COUNT(*) = 1, 'ok', CONCAT('FALTA (tem ', COUNT(*), ')'))
  FROM information_schema.KEY_COLUMN_USAGE
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem'
   AND COLUMN_NAME = 'remetente_id' AND REFERENCED_TABLE_NAME IS NOT NULL);

SET @c10 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA (ainda esta CASCADE?)')
  FROM information_schema.REFERENTIAL_CONSTRAINTS r
  JOIN information_schema.KEY_COLUMN_USAGE k
    ON k.CONSTRAINT_SCHEMA = r.CONSTRAINT_SCHEMA
   AND k.CONSTRAINT_NAME = r.CONSTRAINT_NAME
   AND k.TABLE_NAME = r.TABLE_NAME
 WHERE r.CONSTRAINT_SCHEMA = @bd AND r.TABLE_NAME = 'mensagem'
   AND k.COLUMN_NAME = 'remetente_id' AND r.DELETE_RULE = 'SET NULL');

SET @c11 := (SELECT IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem'
   AND INDEX_NAME = 'idx_mensagem_coleta_id');

SET @c12 := (SELECT IF(COUNT(*) > 0, 'ok', 'FALTA')
  FROM information_schema.STATISTICS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'mensagem'
   AND INDEX_NAME = 'idx_mensagem_coleta_criado');

SELECT 'mensagem: as 5 colunas novas do schema.prisma' AS item, @c2 AS situacao
UNION ALL
SELECT 'mensagem.tipo: enum usuario,sistema na ordem certa' AS item, @c3 AS situacao
UNION ALL
SELECT 'mensagem.tipo: NOT NULL com default usuario' AS item, @c4 AS situacao
UNION ALL
SELECT 'mensagem.evento: os 7 valores na ordem do schema.prisma' AS item, @c5 AS situacao
UNION ALL
SELECT 'mensagem.anexo_conteudo e LONGTEXT (data URL nao cabe em TEXT)' AS item, @c6 AS situacao
UNION ALL
SELECT 'mensagem.remetente_id aceita NULL (mensagem de sistema)' AS item, @c7 AS situacao
UNION ALL
SELECT 'mensagem.texto aceita NULL (mensagem so com imagem)' AS item, @c8 AS situacao
UNION ALL
SELECT 'mensagem.remetente_id tem UMA foreign key' AS item, @c9 AS situacao
UNION ALL
SELECT 'e ela e ON DELETE SET NULL (apagar usuario nao apaga a conversa)' AS item, @c10 AS situacao
UNION ALL
SELECT 'idx_mensagem_coleta_id (consulta de delta do polling)' AS item, @c11 AS situacao
UNION ALL
SELECT 'idx_mensagem_coleta_criado continua existindo' AS item, @c12 AS situacao;

-- Linhas sem autor que não são de sistema. Tem de dar zero: antes
-- desta migration remetente_id era NOT NULL, então nenhuma linha
-- antiga pode ter ficado órfã por causa dela. Se der diferente de
-- zero, alguém gravou mensagem sem remetente e sem marcar como
-- sistema — e a tela não vai saber de quem é o balão.
SELECT 'mensagens sem remetente que nao sao de sistema' AS item,
       COUNT(*) AS quantidade
  FROM mensagem
 WHERE remetente_id IS NULL AND tipo <> 'sistema';

-- Linhas sem texto e sem anexo. Também tem de dar zero: mensagem
-- vazia não é mensagem, e depois de afrouxar `texto` o banco
-- sozinho não impede mais que ela exista. Quem impede é o serviço.
SELECT 'mensagens sem texto e sem anexo' AS item,
       COUNT(*) AS quantidade
  FROM mensagem
 WHERE (texto IS NULL OR texto = '') AND anexo_conteudo IS NULL;
