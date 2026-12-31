const API = "http://127.0.0.1:8000";

function showMsg(el, text, ok=true) {
    el.innerHTML = `<div class="${ok ? 'msg-success' : 'msg-error'}">${text}</div>`;
}

// ===== تسجيل الدخول =====
const loginForm = document.getElementById("loginForm");
if (loginForm) {
    loginForm.addEventListener("submit", async (e) => {
        e.preventDefault();
        const body = {
            email: document.getElementById("loginEmail").value,
            mdp: document.getElementById("loginMdp").value
        };
        try {
            const r = await fetch(`${API}/auth/login`, {
                method: "POST", headers: {"Content-Type": "application/json"},
                body: JSON.stringify(body)
            });
            const data = await r.json();
            if (r.ok) {
                localStorage.setItem("utilisateur_id", data.utilisateur_id);
                showMsg(document.getElementById("loginMsg"), `Connecté (ID: ${data.utilisateur_id})`);
            } else {
                showMsg(document.getElementById("loginMsg"), data.detail || "Erreur", false);
            }
        } catch (err) { showMsg(document.getElementById("loginMsg"), "Serveur injoignable", false); }
    });
}

// ===== إنشاء حساب =====
const registerForm = document.getElementById("registerForm");
if (registerForm) {
    registerForm.addEventListener("submit", async (e) => {
        e.preventDefault();
        const body = {
            email: document.getElementById("regEmail").value,
            nom: document.getElementById("regNom").value,
            telephone: document.getElementById("regTel").value,
            mdp: document.getElementById("regMdp").value,
            role: document.getElementById("regRole").value
        };
        try {
            const r = await fetch(`${API}/auth/register`, {
                method: "POST", headers: {"Content-Type": "application/json"},
                body: JSON.stringify(body)
            });
            const data = await r.json();
            if (r.ok) showMsg(document.getElementById("regMsg"), `Compte créé ID: ${data.utilisateur_id}`);
            else showMsg(document.getElementById("regMsg"), data.detail || "Erreur", false);
        } catch (err) { showMsg(document.getElementById("regMsg"), "Serveur injoignable", false); }
    });
}

// ===== طلب بيع =====
const demandeForm = document.getElementById("demandeForm");
if (demandeForm) {
    demandeForm.addEventListener("submit", async (e) => {
        e.preventDefault();
        const body = {
            utilisateur_id: +document.getElementById("demUtil").value,
            raison_sociale: document.getElementById("demRaison").value,
            nif: document.getElementById("demNif").value,
            telephone: document.getElementById("demTel").value,
            adresse: document.getElementById("demAdresse").value
        };
        try {
            const r = await fetch(`${API}/vendeurs/demande`, {
                method: "POST", headers: {"Content-Type": "application/json"},
                body: JSON.stringify(body)
            });
            const data = await r.json();
            if (r.ok) showMsg(document.getElementById("demMsg"), `Demande ID: ${data.demande_id} - Statut: ${data.statut}`);
            else showMsg(document.getElementById("demMsg"), data.detail || "Erreur", false);
        } catch (err) { showMsg(document.getElementById("demMsg"), "Serveur injoignable", false); }
    });
}

// ===== إنشاء متجر =====
const boutiqueForm = document.getElementById("boutiqueForm");
if (boutiqueForm) {
    boutiqueForm.addEventListener("submit", async (e) => {
        e.preventDefault();
        const body = {
            vendeur_id: +document.getElementById("boutVendeur").value,
            nom: document.getElementById("boutNom").value,
            description: document.getElementById("boutDesc").value
        };
        try {
            const r = await fetch(`${API}/boutiques`, {
                method: "POST", headers: {"Content-Type": "application/json"},
                body: JSON.stringify(body)
            });
            const data = await r.json();
            if (r.ok) showMsg(document.getElementById("boutMsg"), `Boutique ID: ${data.boutique_id}`);
            else showMsg(document.getElementById("boutMsg"), data.detail || "Erreur", false);
        } catch (err) { showMsg(document.getElementById("boutMsg"), "Serveur injoignable", false); }
    });
}

// ===== إضافة منتج =====
const produitForm = document.getElementById("produitForm");
if (produitForm) {
    produitForm.addEventListener("submit", async (e) => {
        e.preventDefault();
        const body = {
            vendeur_id: +document.getElementById("prodVendeur").value,
            boutique_id: +document.getElementById("prodBoutique").value,
            categorie_id: +document.getElementById("prodCat").value,
            nom: document.getElementById("prodNom").value,
            description: document.getElementById("prodDesc").value,
            prix: +document.getElementById("prodPrix").value,
            stock: +document.getElementById("prodStock").value
        };
        try {
            const r = await fetch(`${API}/produits`, {
                method: "POST", headers: {"Content-Type": "application/json"},
                body: JSON.stringify(body)
            });
            const data = await r.json();
            if (r.ok) showMsg(document.getElementById("prodMsg"), `Produit ID: ${data.produit_id} - Statut: ${data.statut}`);
            else showMsg(document.getElementById("prodMsg"), data.detail || "Erreur", false);
        } catch (err) { showMsg(document.getElementById("prodMsg"), "Serveur injoignable", false); }
    });
}

// ===== إنشاء طلب =====
const commandeForm = document.getElementById("commandeForm");
if (commandeForm) {
    commandeForm.addEventListener("submit", async (e) => {
        e.preventDefault();
        const body = {
            acheteur_id: +document.getElementById("acheteurId").value,
            produit_ids: [+document.getElementById("produitId").value],
            quantites: [+document.getElementById("quantite").value]
        };
        try {
            const r = await fetch(`${API}/commandes`, {
                method: "POST", headers: {"Content-Type": "application/json"},
                body: JSON.stringify(body)
            });
            const data = await r.json();
            if (r.ok) showMsg(document.getElementById("commandeMsg"), `Commande ID: ${data.commande_id}`);
            else showMsg(document.getElementById("commandeMsg"), data.detail || "Erreur", false);
        } catch (err) { showMsg(document.getElementById("commandeMsg"), "Serveur injoignable", false); }
    });
}

// ===== البت في المراجعة =====
const revisionForm = document.getElementById("revisionForm");
if (revisionForm) {
    revisionForm.addEventListener("submit", async (e) => {
        e.preventDefault();
        const body = {
            revision_id: +document.getElementById("revId").value,
            superviseur_id: +document.getElementById("revSup").value,
            decision: document.getElementById("revDecision").value,
            commentaire: document.getElementById("revComment").value
        };
        try {
            const r = await fetch(`${API}/revisions/decision`, {
                method: "POST", headers: {"Content-Type": "application/json"},
                body: JSON.stringify(body)
            });
            const data = await r.json();
            if (r.ok) showMsg(document.getElementById("revMsg"), data.message || "OK");
            else showMsg(document.getElementById("revMsg"), data.detail || "Erreur", false);
        } catch (err) { showMsg(document.getElementById("revMsg"), "Serveur injoignable", false); }
    });
    // ===== تسجيل الدفع =====
const paiementForm = document.getElementById("paiementForm");
if (paiementForm) {
    paiementForm.addEventListener("submit", async (e) => {
        e.preventDefault();
        const body = {
            commande_id: +document.getElementById("payCommande").value,
            montant: +document.getElementById("payMontant").value,
            mode: document.getElementById("payMode").value
        };
        try {
            const r = await fetch(`${API}/paiements`, {
                method: "POST", headers: {"Content-Type": "application/json"},
                body: JSON.stringify(body)
            });
            const data = await r.json();
            if (r.ok) showMsg(document.getElementById("paiementMsg"), `Paiement ID: ${data.paiement_id}`);
            else showMsg(document.getElementById("paiementMsg"), data.detail || "Erreur", false);
        } catch (err) { showMsg(document.getElementById("paiementMsg"), "Serveur injoignable", false); }
    });
}

// ===== تحميل المنتجات تلقائياً =====
const produitsList = document.getElementById("produitsList");
if (produitsList) {
    (async () => {
        try {
            const r = await fetch(`${API}/produits`);
            const data = await r.json();
            if (r.ok && data.length > 0) {
                produitsList.innerHTML = data.map(p => `
                    <div class="col-md-4 mb-3">
                        <div class="card h-100">
                            <div class="card-body">
                                <h5 class="card-title">${p.nom}</h5>
                                <p class="card-text">Prix: ${p.prix} MRU</p>
                                <p class="card-text">Stock: ${p.stock}</p>
                                <p class="card-text text-muted">ID: ${p.produit_id}</p>
                            </div>
                        </div>
                    </div>
                `).join("");
            } else {
                produitsList.innerHTML = `<p class="text-muted">Aucun produit disponible.</p>`;
            }
        } catch (err) {
            produitsList.innerHTML = `<p class="text-danger">Erreur de chargement.</p>`;
        }
    })();
}
}