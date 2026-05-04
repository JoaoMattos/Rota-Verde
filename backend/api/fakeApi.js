// =============================================================
// API SIMULADA (Mock) - Recuperação por email, código no console
// =============================================================
const fakeApi = {
    login: (email, password) => new Promise((resolve, reject) => {
        setTimeout(() => {
            const user = mockDatabase.users.find(u => u.email === email && u.password === password);
            if (user) {
                resolve({ token: 'fake-jwt-token-for-testing', user: user });
            } else {
                reject(new Error('Credenciais inválidas.'));
            }
        }, 500);
    }),

    getColetas: () => new Promise((resolve) => {
        setTimeout(() => {
            const coletasComEmpresa = mockDatabase.collections.map(c => ({
                ...c,
                company_name: c.empresa || mockDatabase.companies.find(comp => comp.id === c.company_id)?.name || c.cliente || 'Desconhecida'
            }));
            resolve(coletasComEmpresa);
        }, 500);
    }),

    register: (userData) => new Promise((resolve, reject) => {
        setTimeout(() => {
            const emailExists = mockDatabase.users.find(u => u.email === userData.email);
            if (emailExists) { reject(new Error('Email já cadastrado.')); return; }

            let newCompanyId = null;

            if (userData.userType === 'Pessoa Fisica') {
                const cpfExists = mockDatabase.users.find(u => u.cpf === userData.cpf);
                if (cpfExists) { reject(new Error('CPF já cadastrado.')); return; }
            } else if (userData.userType === 'Empresa') {
                const cnpjExists = mockDatabase.users.find(u => u.cnpj === userData.cnpj);
                if (cnpjExists) { reject(new Error('CNPJ já cadastrado.')); return; }

                newCompanyId = Math.max(0, ...mockDatabase.companies.map(c => c.id)) + 1;
                const newCompany = { id: newCompanyId, name: userData.fullName, type: 'Geradora' };
                mockDatabase.companies.push(newCompany);
                console.log("Nova empresa cadastrada (Mock):", newCompany);
            }

            const newId = Math.max(0, ...mockDatabase.users.map(u => u.id)) + 1;
            const newUser = {
                id: newId,
                company_id: newCompanyId,
                full_name: userData.fullName,
                email: userData.email,
                password: userData.password,
                role: userData.userType,
                cpf: userData.cpf || null,
                cnpj: userData.cnpj || null,
                address: userData.address,
                cep: userData.cep,
                number: userData.number,
                latitude: userData.latitude || null,
                longitude: userData.longitude || null
            };
            mockDatabase.users.push(newUser);

            console.log("Novo usuário cadastrado (Mock):", newUser);
            resolve({ message: 'Usuário cadastrado com sucesso!' });
        }, 500);
    }),

    updateUser: (userId, updatedData) => new Promise((resolve, reject) => {
        setTimeout(() => {
            const emailInUse = mockDatabase.users.find(
                u => u.email === updatedData.email && u.id !== userId
            );
            if (emailInUse) {
                reject(new Error('Este email já está em uso por outra conta.'));
                return;
            }
            let updatedUser = null;
            mockDatabase.users = mockDatabase.users.map(u => {
                if (u.id === userId) {
                    updatedUser = { ...u, ...updatedData };
                    return updatedUser;
                }
                return u;
            });
            if (updatedUser) {
                console.log("Usuário atualizado (Mock):", updatedUser);
                resolve(updatedUser);
            } else {
                reject(new Error('Usuário não encontrado.'));
            }
        }, 500);
    }),

    getNotifications: () => new Promise((resolve) => {
        setTimeout(() => {
            resolve(mockDatabase.notifications);
        }, 300);
    }),

    markNotificationsAsRead: () => new Promise((resolve) => {
        setTimeout(() => {
            mockDatabase.notifications.forEach(n => { n.unread = false; });
            resolve([...mockDatabase.notifications]);
        }, 200);
    }),

    getMaterialTypes: () => new Promise((resolve) => {
        setTimeout(() => {
            resolve(mockDatabase.materialTypes);
        }, 200);
    }),

    createCollection: async (collectionData) => {
        const user = mockDatabase.users.find(u => u.id === collectionData.userId);
        if (!user) { throw new Error("Usuário não encontrado."); }

        let collectionLatitude = user.latitude;
        let collectionLongitude = user.longitude;
        const fullAddress = `${user.address}, ${user.number}`;

        console.log(`Tentando geocodificar endereço: ${fullAddress}`);

        try {
            const nominatimUrl = `https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(fullAddress)}&format=json&limit=1&addressdetails=1&countrycodes=br`;
            const response = await fetch(nominatimUrl);
            if (response.ok) {
                const geoData = await response.json();
                if (geoData && geoData.length > 0) {
                    const location = geoData[0];
                    collectionLatitude = parseFloat(location.lat);
                    collectionLongitude = parseFloat(location.lon);
                    console.log(`Geocodificação bem-sucedida para ${fullAddress}: Lat ${collectionLatitude}, Lng ${collectionLongitude}`);
                } else {
                    console.warn(`Nominatim não encontrou coordenadas para: ${fullAddress}. Usando fallback.`);
                }
            } else {
                console.warn(`Erro na API Nominatim: ${response.statusText}. Usando fallback.`);
            }
        } catch (error) {
            console.warn("Erro ao tentar geocodificar com Nominatim (usando fallback):", error);
        }

        if (!collectionLatitude || !collectionLongitude) {
            console.warn(`Coordenadas não encontradas para ${user.full_name}. Usando localização padrão (Centro BH).`);
            collectionLatitude = -19.9167;
            collectionLongitude = -43.9345;
        }

        await new Promise(resolve => setTimeout(resolve, 500));

        const newId = Math.max(0, ...mockDatabase.collections.map(c => c.collection_id)) + 1;
        const newCollection = {
            collection_id: newId,
            company_id: user.company_id || null,
            user_id: user.id,
            status: 'Pendente',
            address: fullAddress,
            latitude: collectionLatitude,
            longitude: collectionLongitude,
            notes: collectionData.observacoes,
            cliente: user.full_name,
            empresa: user.full_name,
            materiais: collectionData.materiais,
            quantidade: collectionData.quantidade,
            observacoes: collectionData.observacoes
        };
        mockDatabase.collections.push(newCollection);

        const newNotification = {
            id: Math.max(0, ...mockDatabase.notifications.map(n => n.id)) + 1,
            type: 'new_collection',
            message: `Nova coleta pendente: ${user.full_name}`,
            time: 'Agora mesmo',
            unread: true
        };
        mockDatabase.notifications.push(newNotification);

        console.log("Nova coleta criada (Mock):", newCollection);
        return newCollection;
    },

    getMessages: (collectionId) => new Promise((resolve) => {
        setTimeout(() => {
            const msgs = mockDatabase.messages.filter(m => m.collection_id === collectionId);
            resolve(msgs);
        }, 300);
    }),

    sendMessage: (collectionId, senderRole, text) => new Promise((resolve) => {
        setTimeout(() => {
            const newMessage = {
                id: Math.max(0, ...mockDatabase.messages.map(m => m.id)) + 1,
                collection_id: collectionId,
                sender_role: senderRole,
                text: text,
                timestamp: new Date().toISOString()
            };
            mockDatabase.messages.push(newMessage);
            resolve(newMessage);
        }, 300);
    }),

    requestPasswordReset: (email) => new Promise((resolve, reject) => {
        setTimeout(() => {
            const userExists = mockDatabase.users.find(u => u.email === email);
            if (userExists) {
                const code = Math.floor(100000 + Math.random() * 900000).toString();
                mockRecoveryStore[email] = code;
                console.log(`[Mock API] Código de recuperação para ${email}: ${code}`);
                resolve({ message: 'Código enviado com sucesso (ver console).' });
            } else {
                console.log(`[Mock API] Solicitação de reset para email INEXISTENTE: ${email}`);
                resolve({ message: 'Se o email existir, um código será enviado (ver console).' });
            }
        }, 500);
    }),

    verifyRecoveryCode: (email, code) => new Promise((resolve, reject) => {
        setTimeout(() => {
            if (mockRecoveryStore[email] && mockRecoveryStore[email] === code) {
                resolve({ message: 'Código verificado.' });
            } else {
                reject(new Error('Código de recuperação inválido ou expirado.'));
            }
        }, 500);
    }),

    resetPassword: (email, code, newPassword) => new Promise((resolve, reject) => {
        setTimeout(() => {
            if (mockRecoveryStore[email] && mockRecoveryStore[email] === code) {
                let userFound = false;
                mockDatabase.users = mockDatabase.users.map(u => {
                    if (u.email === email) {
                        userFound = true;
                        return { ...u, password: newPassword };
                    }
                    return u;
                });
                if (userFound) {
                    delete mockRecoveryStore[email];
                    console.log(`[Mock API] Senha para ${email} foi redefinida.`);
                    resolve({ message: 'Senha redefinida com sucesso!' });
                } else {
                    reject(new Error('Usuário não encontrado durante o reset.'));
                }
            } else {
                reject(new Error('Código de recuperação inválido. Tente novamente.'));
            }
        }, 500);
    }),
};