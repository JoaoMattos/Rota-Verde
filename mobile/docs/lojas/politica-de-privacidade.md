# Política de Privacidade do Rota Verde (RASCUNHO)

> **Isto é um rascunho técnico, não um parecer jurídico.** Descreve o que o
> aplicativo e a plataforma fazem **hoje, conforme o código**, para que um
> advogado revise e o João publique numa **URL pública** (as duas lojas pedem
> essa URL no cadastro). Os trechos **[A CONFIRMAR]** e **[A DEFINIR]** dependem
> de uma decisão ou de um dado que o código não tem. **Não publique antes de
> preencher e revisar cada um.**
>
> Quando o aplicativo mudar o que coleta, esta política muda junto, e também as
> respostas de "Segurança dos dados" (Google Play) e "Privacidade do app"
> (App Store) em `fichas-das-lojas.md`, e o manifesto
> `ios/Runner/PrivacyInfo.xcprivacy`. Um teste confere a lista de permissões.

---

## 1. Quem somos

O **Rota Verde** é uma plataforma de compra, venda e transporte de resíduos
recicláveis, com versão web e aplicativo para Android e iPhone.

**Controlador dos dados:** [A DEFINIR: nome dos responsáveis ou razão social,
CPF/CNPJ e endereço].
**Contato e Encarregado (LGPD):** [A DEFINIR: nome do encarregado] ·
`contato@rotaverde.com.br`.

## 2. Que dados coletamos, para quê e com que base

| Dado | De onde vem | Para quê | Base legal (LGPD, art. 7º) [A CONFIRMAR] |
|---|---|---|---|
| Nome, e-mail, senha (guardada só como resumo criptográfico) | Cadastro | Criar e acessar a conta | Execução de contrato |
| CPF ou CNPJ, razão social | Cadastro e documentos fiscais | Identificar as partes e emitir NF-e e MTR | Execução de contrato; obrigação legal |
| Endereço e CEP | Cadastro | Indicar de onde sai e para onde vai o material; mostrar lotes por região | Execução de contrato |
| Telefone de contato | Cadastro pela web, quando informado | A outra parte da operação entrar em contato | Execução de contrato |
| Dados da operação: material, quantidade, preço, propostas, agendamento, estado do pagamento, notas fiscais | Uso do aplicativo | Realizar a compra, a venda e a entrega | Execução de contrato; obrigação legal |
| Fotos (do recebimento e das mensagens) | Câmera ou galeria, quando você escolhe | Comprovar o recebimento; conversar sobre a entrega | Execução de contrato |
| Mensagens | Conversa por entrega | Combinar a entrega entre as partes da operação | Execução de contrato |
| **Localização precisa** | GPS do aparelho, **somente** quando a transportadora escolhe compartilhar a posição numa entrega | O comprador daquela carga ver onde ela está | **Consentimento** (pedido a cada viagem, com o texto abaixo) |
| Denúncias que você faz (o que denunciou, o motivo, o seu nome e o número da sua conta) | O aplicativo prepara o e-mail, e **você o envia** do seu aplicativo de e-mail | Analisar a denúncia e agir sobre conteúdo impróprio | Legítimo interesse; obrigação das lojas de aplicativos |
| Registro de uso (rota chamada, resultado, endereço IP, data e hora) | Servidor | Segurança, diagnóstico e auditoria do painel de administração | Legítimo interesse |
| Preferências (tema, avisos) | Configurações | Lembrar suas escolhas | Execução de contrato |

**O aplicativo não faz rastreamento, não mostra anúncios, não usa SDK de
publicidade nem de estatística e não vende dados.** Hoje o aplicativo **não envia
relatório de falhas** ao servidor.

### Localização

O Rota Verde **não lê a localização fora do compartilhamento**. Quando a
transportadora liga o compartilhamento, depois de ler e aceitar um texto que
explica o que é enviado, a quem e por quanto tempo:

- o aparelho envia a posição **durante a viagem**, mesmo com a tela bloqueada,
  porque a pessoa está dirigindo (no Android há um aviso fixo na barra de
  notificações; no iPhone, a barra azul do sistema);
- **só a última posição é guardada**, sem histórico do trajeto;
- **só o comprador daquela entrega** (e a própria transportadora) a vê; o vendedor
  não;
- ela é **apagada** quando a pessoa para de compartilhar, quando a carga deixa de
  estar em trânsito ou quando a entrega muda de transportadora;
- o servidor guarda **o início e o fim** do compartilhamento (sem coordenadas)
  para auditoria, e a **versão do texto do consentimento** aceito.

A pessoa pode parar a qualquer momento, no próprio aplicativo ou nos ajustes do
aparelho.

## 3. Com quem compartilhamos

| Quem | O que recebe | Por quê |
|---|---|---|
| **As outras partes da operação** (vendedor, comprador, transportadora) | Nome, empresa, contato e dados da operação; fotos e mensagens trocadas na entrega; a posição da carga (só o comprador) | É o objetivo da plataforma |
| **Hospedagem do servidor e do banco de dados** [A CONFIRMAR: nomes e países dos provedores; hoje a API roda em `rota-verde-api.onrender.com`] | Todos os dados acima, guardados no servidor | Fazer a plataforma funcionar |
| **Serviço público de consulta de CEP** (AwesomeAPI) | **Só o CEP digitado**, a partir do aparelho, para preencher o endereço | Facilitar o cadastro |
| **Provedor de pagamento** [A DEFINIR] | Hoje **nenhum**: os pagamentos são **simulados** (tarja SIMULADO) e nenhum número de cartão é digitado nem guardado | Quando houver provedor real, esta política muda antes |
| Autoridades | Dados exigidos por lei ou ordem judicial | Obrigação legal |

Não compartilhamos dados com anunciantes nem com corretores de dados.

## 4. Por quanto tempo guardamos

[A DEFINIR: prazo por tipo de dado, com um advogado.] O que o código faz hoje:

- **Conta e dados da operação:** enquanto a conta existir, e depois dela o que a
  lei mandar guardar (por exemplo, documentos fiscais já emitidos).
- **Posição da carga:** só a última, apagada como descrito na seção 2.
- **Fila de ações sem sinal (no aparelho):** fica num arquivo da pasta privada do
  aplicativo, fora do backup automático, e é **apagada ao sair da conta**.
- **Sessão:** guardada no armazenamento seguro do aparelho (Keychain no iPhone,
  Keystore no Android) até você sair ou ela expirar.
- **Registro de uso:** [A DEFINIR: prazo de retenção do log].

## 5. Seus direitos (LGPD, art. 18)

Você pode pedir **confirmação** de que tratamos seus dados, **acesso**,
**correção**, **anonimização, bloqueio ou eliminação**, **portabilidade**,
**informação sobre com quem compartilhamos**, **revogar o consentimento** e
**reclamar à ANPD**.

- **Excluir a conta:** no aplicativo, em **Mais › Configurações › Privacidade ›
  Excluir minha conta**. Você digita a senha de novo. [A CONFIRMAR: o que o
  servidor apaga e o que mantém por obrigação legal; esse texto precisa ser o
  mesmo da tela.]
- **Os demais pedidos:** por e-mail, para `contato@rotaverde.com.br`, a partir do
  endereço do cadastro. [A DEFINIR: prazo de resposta.]
- **Exportar seus dados** pelo aplicativo **ainda não existe**: o pedido é por
  e-mail. [A ATUALIZAR quando o servidor tiver `GET /users/me/dados`: o
  aplicativo já traz o botão em **Privacidade › Exportar meus dados**, que
  aparece sozinho; este item passa a apontar para ele.]
- **Bloquear alguém** no aplicativo só vale quando o servidor tiver a rota (o
  aplicativo já traz o botão, escondido até lá). [A ATUALIZAR junto com a
  rota, dizendo o que o bloqueio faz e o que não faz.]

## 6. Segurança

Todo o tráfego usa **HTTPS**. A senha é guardada só como resumo criptográfico. A
sessão no aparelho fica no armazenamento seguro do sistema. O acesso ao painel de
administração é restrito a contas com esse papel, e cada ação sensível deixa
registro. Nenhum sistema é totalmente seguro: se houver incidente que possa
causar dano relevante, avisaremos você e a ANPD, como a lei manda.

## 7. Menores de idade

O Rota Verde é para **empresas, cooperativas, transportadoras e profissionais
maiores de 18 anos** (o cadastro pede CPF ou CNPJ). Não é feito para crianças.

## 8. Transferência para fora do Brasil

[A CONFIRMAR: onde ficam os servidores. Se estiverem fora do Brasil, citar o
país e a garantia usada, conforme os artigos 33 a 36 da LGPD.]

## 9. Mudanças nesta política

Quando mudarmos esta política, publicaremos a nova versão nesta página, com a
data, e avisaremos no aplicativo quando a mudança for relevante. **Versão:**
[DATA DA PUBLICAÇÃO].

## 10. Contato

`contato@rotaverde.com.br`
