# Rota Verde — Aplicativo Mobile

Aplicativo móvel multiplataforma (Android & iOS) para a plataforma Rota Verde de gestão e intermediação de resíduos recicláveis.

---

## 1. Decisão de Arquitetura: Localização do Código

O código do aplicativo reside na pasta `mobile/` dentro do repositório principal `Rota-Verde` (**monorepo**).

**Justificativa técnica:**
A API e as interfaces de cliente estão em evolução ativa simultânea (máquina de estados de compra, modelos de comissão, pagamentos e documentos fiscais). Manter o cliente mobile no mesmo repositório permite que alterações de contrato sejam validadas em conjunto, prevenindo divergências silenciosas de API em tempo de execução e simplificando o fluxo de integração entre múltiplos desenvolvedores e agentes.

---

## 2. Versão do SDK

- **Flutter:** `3.44.4` (canal `stable`)
- **Dart:** `3.12.2`
- Versão fixada via `.fvmrc` na raiz deste diretório.

---

## 3. Como Rodar (4 Linhas)

```bash
cd mobile
flutter pub get
flutter run -d chrome     # Ou -d android / -d ios
```

---

## 4. Ambientes de Execução

A seleção de ambiente é realizada em tempo de compilação sem necessidade de editar código:

```bash
# Ambiente de Desenvolvimento (padrão)
flutter run --dart-define=ENV=dev

# Ambiente de Homologação (QAS)
flutter run --dart-define=ENV=qas

# Ambiente de Produção (PRD)
flutter run --dart-define=ENV=prd

# URL customizada (opcional)
flutter run --dart-define=API_URL=http://localhost:3000/api
```

> **Atenção:** Nenhuma chave privada, token de autenticação ou credencial deve ser incluída no repositório. Variáveis sensíveis devem ser injetadas exclusivamente via `--dart-define` ou arquivo de variáveis local não versionado.

---

## 5. Estrutura de Pastas

```
mobile/lib/
├── core/
│   ├── config/       # Configurações de ambiente (env.dart)
│   ├── theme/        # Tokens visuais (cores, tipografia, espaçamento, temas)
│   └── constants/    # Constantes globais
├── features/         # Módulos verticais por funcionalidade
│   ├── auth/         # Autenticação e sessão (#61, #62)
│   ├── discovery/    # Mapa de resíduos e filtros (#64)
│   ├── waste_registration/ # Cadastro de resíduos em 5 etapas (#65)
│   ├── transactions/ # Compras, propostas e pagamentos (#66, #67, #68, #71)
│   ├── routes/       # Gestão de rotas e rastreamento (#69, #75)
│   ├── chat/         # Chat em tempo real por transação (#70)
│   ├── reports/      # Relatórios e indicadores (#72)
│   └── profile/      # Perfil do usuário e configurações (#73)
└── main.dart         # Ponto de entrada e scaffold inicial
```
