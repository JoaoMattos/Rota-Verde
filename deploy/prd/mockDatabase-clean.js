// =============================================================
// SIMULAÇÃO DO BACKEND - BASE DE DADOS (PRODUÇÃO - LIMPO)
// =============================================================
const mockDatabase = {
    users: [],
    companies: [],
    profiles: [],
    collections: [],
    notifications: [],
    messages: [],
    materialTypes: [
        "Plástico (PET, Embalagens)",
        "Papel (Jornal, Revista)",
        "Papelão (Caixas)",
        "Vidro (Garrafas, Potes)",
        "Metal (Latas de Alumínio, Aço)",
        "Óleo de Cozinha Usado",
        "Eletrônicos (Pequeno porte)"
    ]
};

const mockRecoveryStore = {};
