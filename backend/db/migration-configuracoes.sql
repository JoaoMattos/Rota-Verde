-- =============================================================
-- ROTA VERDE — Migration: tela de Configuracoes (issue #31)
-- Preferencias do usuario numa coluna JSON
-- Data: 2026-09-19
-- MySQL 5.7 compativel
--
-- O que esta migration faz:
--
--   1. acrescenta `usuario.preferencias` (JSON, NULL), onde ficam
--      o tema escolhido e as chaves de notificacao.
--
-- E so isso. UMA coluna, UMA tabela. Leia abaixo por que.
--
-- POR QUE UMA COLUNA JSON E NAO UMA TABELA DE CHAVE/VALOR
--
--   Uma `usuario_preferencia (usuario_id, chave, valor)` seria a
--   forma normalizada, e seria a escolha certa se alguma consulta
--   precisasse filtrar usuarios POR preferencia ("quem desligou
--   pagamento"). Nenhuma precisa.
--
--   O padrao de leitura real e o oposto: as preferencias sao
--   SEMPRE lidas juntas. A tela de Configuracoes pede o conjunto
--   inteiro de uma vez, e o backend, toda vez que vai criar uma
--   notificacao, precisa do bloco inteiro daquele usuario para
--   decidir se grava. Esse segundo caso e o que pesa: a criacao
--   de notificacao acontece em 30 pontos do fluxo de compra. Com
--   a coluna, a decisao custa um SELECT de uma linha que o codigo
--   ja tem em maos na maioria dos casos; com a tabela, custa uma
--   consulta a mais em cada um desses 30 pontos.
--
--   O precedente ja existe nesta mesma tabela e e da mesma casa:
--   `usuario.documentos` e `usuario.certificados` sao JSON pelo
--   mesmo motivo — conteudo lido em bloco, nunca filtrado.
--
--   O preco, e ele e real: o banco nao valida o conteudo. Quem
--   valida e o DTO de PATCH /preferencias, e quem LE trata
--   conteudo estranho como ausente. Um objeto malformado nao pode
--   derrubar a criacao de notificacao.
--
-- FORMA DO OBJETO GRAVADO
--
--   {
--     "aparencia":    { "tema": "claro" | "escuro" | "sistema" },
--     "notificacoes": { "negocio": true, "pagamento": false, ... }
--   }
--
--   `aparencia` e opaco para o backend: ele guarda e devolve, e
--   quem decide o que fazer com o valor e a tela. `notificacoes`
--   NAO e opaco — o backend le e obedece, porque o criterio de
--   aceite da issue diz que a preferencia tem de ser respeitada e
--   quem cria notificacao e o backend.
--
--   Coluna NULL, ou categoria ausente do objeto, significa
--   LIGADA. Quem nunca abriu Configuracoes continua recebendo
--   tudo, exatamente como antes desta entrega.
--
-- O QUE ESTA MIGRATION NAO FAZ, de proposito:
--
--   nao toca na tabela `sessao`. Ela existe no schema e nenhuma
--   linha de codigo escreve nela; a secao "Sessoes" da tela nasce
--   DESABILITADA justamente por isso. Encerrar sessao remota exige
--   decisao de arquitetura que esta entrega nao toma (hoje o JWT
--   vale ate expirar e o guard nao consulta o banco), e mexer na
--   tabela aqui daria a impressao de que a funcionalidade esta a
--   caminho.
--
--   nao acrescenta valor nenhum ao enum `notificacao.tipo`. O
--   agrupamento dos 27 valores em categorias e coisa de codigo
--   (src/notificacoes/categorias-notificacao.ts), nao de banco.
--   Gravar a categoria numa coluna duplicaria a verdade em dois
--   lugares que teriam de ser mantidos em acordo a mao.
--
--   nao faz UPDATE em nenhuma linha existente. A coluna nasce
--   NULL para todo mundo, e NULL ja e a resposta certa: tudo
--   ligado, tema do sistema.
--
-- =============================================================
-- SELECIONE O BANCO ANTES DE RODAR.
--
-- Este arquivo NAO tem `USE banco;` de proposito: ele serve aos
-- tres ambientes (dev, qas, prd), e fixar o nome aqui faria o
-- arquivo rodar no lugar errado se alguem esquecesse de trocar.
--
-- A consequencia e que ele precisa de um banco ja selecionado na
-- conexao. Sem isso, `DATABASE()` volta NULL e a primeira
-- instrucao falha com:
--     #1046 - Nenhum banco de dados foi selecionado
--
-- No phpMyAdmin: clique no NOME DO BANCO na barra lateral antes
-- de abrir a aba Importar. O topo da pagina tem que dizer
-- "Servidor: localhost » Banco de dados: joao1748_rotaverde_dev".
--
-- Na linha de comando:  mysql NOME_DO_BANCO < este-arquivo.sql
-- =============================================================
--
-- RODE ANTES: rota-verde-mysql.sql, que cria a tabela `usuario`.
-- A segunda linha da saida avisa se essa dependencia nao estiver
-- satisfeita.
--
-- PODE RODAR MAIS DE UMA VEZ. Cada passo confere antes se ja foi
-- aplicado, via information_schema, e pula o que ja existe.
--
-- Nao usa DELIMITER nem stored procedure de proposito: assim roda
-- igual no cliente de linha de comando, no phpMyAdmin e em
-- qualquer ferramenta grafica.
--
-- No fim ha uma conferencia que diz, item por item, o que esta
-- aplicado. Leia a saida antes de dar a migracao por concluida.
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
-- O nome do banco e capturado AQUI, uma vez so, e nao consultado
-- com DATABASE() a cada passo.
--
-- Motivo, descoberto ao rodar isto de verdade em 15/09/2026: o
-- phpMyAdmin troca o contexto da conexao para `information_schema`
-- quando a consulta aponta para la. A partir daquele ponto
-- DATABASE() deixa de valer o banco escolhido, as guardas passam
-- a dizer "nao existe" para coluna que existe, e a segunda
-- execucao tentaria criar tudo de novo — quebrando exatamente a
-- idempotencia que este arquivo promete.
--
-- Esta linha nao consulta tabela nenhuma, entao roda no contexto
-- certo.
-- -------------------------------------------------------------
SET @bd := DATABASE();

-- Primeira coisa que aparece na saida: em qual banco isto vai mexer.
-- Confira antes de ler o resto. Se disser que nao ha banco escolhido,
-- pare aqui — o que vem depois vai falhar com #1046 de qualquer jeito.
SELECT CONCAT('Aplicando no banco: ',
              IFNULL(@bd, '>>> NENHUM BANCO SELECIONADO — PARE <<<')) AS passo;
-- Segunda coisa: a dependencia. Sem a tabela `usuario` nao ha o
-- que alterar, e o ALTER abaixo falharia.

SET @c1 := (SELECT IF(COUNT(*) > 0,
          'Dependencia ok: tabela usuario existe',
          '>>> FALTA RODAR rota-verde-mysql.sql ANTES — PARE <<<') 
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'usuario');

SELECT @c1 AS item, '' AS situacao;

-- =============================================================
-- BLOCO 1: usuario.preferencias
--
-- JSON e NULL, nao JSON NOT NULL DEFAULT ('{}'), e a diferenca
-- importa para a leitura:
--
--   NULL diz "este usuario nunca abriu Configuracoes", que e
--   informacao de verdade. '{}' diria "ele abriu e nao escolheu
--   nada", que e outra coisa. As duas produzem o mesmo
--   comportamento hoje (tudo ligado), mas so a primeira permite
--   saber depois quantas contas realmente visitaram a tela.
--
--   Alem disso, o MySQL 5.7 nao aceita DEFAULT literal em coluna
--   JSON sem os parenteses de expressao, e o suporte a DEFAULT
--   por expressao varia entre 5.7 e 8.0. NULL nao tem esse
--   problema em versao nenhuma.
--
-- AFTER documentos para a coluna nascer ao lado das outras duas
-- colunas JSON da tabela (`certificados`, `documentos`), na mesma
-- ordem em que o campo aparece em schema.prisma. Os dois arquivos
-- sao mantidos a mao e conferidos a olho; coluna fora de ordem e
-- a divergencia que mais facilmente passa despercebida numa
-- revisao.
-- =============================================================

SET @ja := (SELECT COUNT(*) FROM information_schema.COLUMNS
            WHERE TABLE_SCHEMA = @bd
              AND TABLE_NAME = 'usuario' AND COLUMN_NAME = 'preferencias');
SET @sql := IF(@ja = 0,
  'ALTER TABLE usuario ADD COLUMN preferencias JSON NULL COMMENT ''Preferencias da tela de Configuracoes: {aparencia:{tema}, notificacoes:{categoria:bool}}. NULL = nunca abriu a tela = tudo ligado'' AFTER documentos',
  'SELECT ''usuario.preferencias: ja existia'' AS passo');
PREPARE st FROM @sql; EXECUTE st; DEALLOCATE PREPARE st;

-- =============================================================
-- CONFERENCIA
--
-- Leia esta saida antes de dar a migracao por concluida. Se
-- qualquer linha disser FALTA, a migracao nao terminou: rode o
-- arquivo de novo.
-- =============================================================

SELECT 'CONFERENCIA DA MIGRATION' AS '';
SET @c2 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA') 
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'usuario'
   AND COLUMN_NAME = 'preferencias');

-- Tipo JSON e nao TEXT. Um TEXT aceitaria tudo e faria o Prisma
-- devolver string em vez de objeto, quebrando a leitura sem erro
-- nenhum no caminho.

SET @c3 := (SELECT IF(LOWER(DATA_TYPE) = 'json', 'ok', CONCAT('FALTA (esta: ', DATA_TYPE, ')'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'usuario'
   AND COLUMN_NAME = 'preferencias');

-- Aceita NULL, porque NULL e o estado inicial legitimo de toda
-- conta que ainda nao abriu a tela. NOT NULL aqui obrigaria um
-- UPDATE em toda a tabela e apagaria essa distincao.

SET @c4 := (SELECT IF(IS_NULLABLE = 'YES', 'ok', 'FALTA')
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'usuario'
   AND COLUMN_NAME = 'preferencias');

-- As tres colunas JSON da tabela continuam existindo. Esta linha
-- pega o acidente de um ALTER mal escrito ter substituido uma das
-- antigas em vez de acrescentar a nova.

SET @c5 := (SELECT IF(COUNT(*) = 3, 'ok', CONCAT('FALTA (', COUNT(*), ' de 3)'))
  FROM information_schema.COLUMNS
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'usuario'
   AND COLUMN_NAME IN ('certificados','documentos','preferencias'));

-- A tabela `sessao` tem de continuar intocada: a secao Sessoes da
-- tela nasce desabilitada e nada desta entrega escreve nela.

SET @c6 := (SELECT IF(COUNT(*) = 1, 'ok', 'FALTA (a tabela sumiu?)')
  FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = @bd AND TABLE_NAME = 'sessao');

SELECT 'usuario.preferencias existe' AS item, @c2 AS situacao
UNION ALL
SELECT 'usuario.preferencias e do tipo JSON' AS item, @c3 AS situacao
UNION ALL
SELECT 'usuario.preferencias aceita NULL (conta que nunca abriu a tela)' AS item, @c4 AS situacao
UNION ALL
SELECT 'usuario: as 3 colunas JSON (certificados, documentos, preferencias)' AS item, @c5 AS situacao
UNION ALL
SELECT 'sessao continua existindo e intocada por esta migration' AS item, @c6 AS situacao;

-- Linhas com preferencias gravadas que nao sao objeto JSON.
-- Tem de dar zero. O DTO de PATCH /preferencias so grava objeto;
-- se aparecer aqui um array ou um escalar, alguem escreveu na
-- coluna por fora da rota — provavelmente pelo PATCH /users/me,
-- que aceita corpo livre.
--
-- JSON_TYPE existe no MySQL 5.7. Se o servidor for mais antigo,
-- esta linha falha e o resto da migration ja terminou: pode
-- ignorar.
SELECT 'linhas com preferencias que nao sao objeto JSON' AS item,
       COUNT(*) AS quantidade
  FROM usuario
 WHERE preferencias IS NOT NULL
   AND JSON_TYPE(preferencias) <> 'OBJECT';
