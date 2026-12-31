from fastapi import FastAPI
from pydantic import BaseModel, EmailStr
import oracledb
from typing import List
from .db import get_connection
from .exceptions import handle_ora_error

app = FastAPI(title="Projet Oracle E-Commerce API", version="1.0")

from fastapi.middleware.cors import CORSMiddleware

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

class RegisterInput(BaseModel):
    email: EmailStr
    nom: str
    telephone: str
    mdp: str
    role: str

class LoginInput(BaseModel):
    email: EmailStr
    mdp: str

class VendeurDemandeInput(BaseModel):
    utilisateur_id: int
    raison_sociale: str
    nif: str
    telephone: str
    adresse: str

class BoutiqueInput(BaseModel):
    vendeur_id: int
    nom: str
    description: str

class ProduitInput(BaseModel):
    vendeur_id: int
    boutique_id: int
    categorie_id: int
    nom: str
    description: str
    prix: float
    stock: int

class RevisionDecisionInput(BaseModel):
    revision_id: int
    superviseur_id: int
    decision: str
    commentaire: str

class CommandeInput(BaseModel):
    acheteur_id: int
    produit_ids: List[int]
    quantites: List[int]

class PaiementInput(BaseModel):
    commande_id: int
    montant: float
    mode: str

# ====== Endpoints ======

@app.post("/auth/register")
def register(data: RegisterInput):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                out_id = cur.var(oracledb.NUMBER)
                cur.callproc(
                    "ecom_owner.pkg_securite.creer_utilisateur",
                    [data.email, data.nom, data.telephone, data.mdp, data.role, out_id]
                )
                conn.commit()
                return {"utilisateur_id": int(out_id.getvalue())}
    except oracledb.DatabaseError as e:
        handle_ora_error(e)

@app.post("/auth/login")
def login(data: LoginInput):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                result = cur.callfunc(
                    "ecom_owner.pkg_securite.authentifier",
                    oracledb.NUMBER,
                    [data.email, data.mdp]
                )
                return {"utilisateur_id": int(result)}
    except oracledb.DatabaseError as e:
        handle_ora_error(e)

@app.post("/vendeurs/demande")
def soumettre_vendeur(data: VendeurDemandeInput):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                out_demande_id = cur.var(oracledb.NUMBER)
                out_statut = cur.var(oracledb.STRING)
                cur.callproc(
                    "ecom_owner.pkg_validation.soumettre_vendeur",
                    [data.utilisateur_id, data.raison_sociale, data.nif,
                     data.telephone, data.adresse, out_demande_id, out_statut]
                )
                conn.commit()
                return {"demande_id": int(out_demande_id.getvalue()), "statut": out_statut.getvalue()}
    except oracledb.DatabaseError as e:
        handle_ora_error(e)

@app.post("/boutiques")
def creer_boutique(data: BoutiqueInput):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                out_id = cur.var(oracledb.NUMBER)
                cur.callproc(
                    "ecom_owner.pkg_validation.creer_boutique",
                    [data.vendeur_id, data.nom, data.description, out_id]
                )
                conn.commit()
                return {"boutique_id": int(out_id.getvalue())}
    except oracledb.DatabaseError as e:
        handle_ora_error(e)

@app.post("/produits")
def ajouter_produit(data: ProduitInput):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                out_id = cur.var(oracledb.NUMBER)
                out_statut = cur.var(oracledb.STRING)
                cur.callproc(
                    "ecom_owner.pkg_validation.ajouter_produit",
                    [data.vendeur_id, data.boutique_id, data.categorie_id,
                     data.nom, data.description, data.prix, data.stock, out_id, out_statut]
                )
                conn.commit()
                return {"produit_id": int(out_id.getvalue()), "statut": out_statut.getvalue()}
    except oracledb.DatabaseError as e:
        handle_ora_error(e)

@app.post("/revisions/decision")
def decider_revision(data: RevisionDecisionInput):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                cur.callproc(
                    "ecom_owner.pkg_validation.decider_revision",
                    [data.revision_id, data.superviseur_id, data.decision, data.commentaire]
                )
                conn.commit()
                return {"message": "Decision enregistree"}
    except oracledb.DatabaseError as e:
        handle_ora_error(e)

@app.post("/commandes")
def creer_commande(data: CommandeInput):
    if len(data.produit_ids) != len(data.quantites):
        return {"error": "Listes produit_ids et quantites doivent avoir la meme taille"}
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                produit_list = conn.gettype("SYS.ODCINUMBERLIST")
                p_ids = produit_list.newobject()
                q_vals = produit_list.newobject()
                for pid in data.produit_ids:
                    p_ids.append(pid)
                for q in data.quantites:
                    q_vals.append(q)

                out_id = cur.var(oracledb.NUMBER)
                cur.callproc(
                    "ecom_owner.pkg_commande.creer_commande",
                    [data.acheteur_id, p_ids, q_vals, out_id]
                )
                conn.commit()
                return {"commande_id": int(out_id.getvalue())}
    except oracledb.DatabaseError as e:
        handle_ora_error(e)

@app.post("/paiements")
def enregistrer_paiement(data: PaiementInput):
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                out_id = cur.var(oracledb.NUMBER)
                cur.callproc(
                    "ecom_owner.pkg_commande.enregistrer_paiement",
                    [data.commande_id, data.montant, data.mode, out_id]
                )
                conn.commit()
                return {"paiement_id": int(out_id.getvalue())}
    except oracledb.DatabaseError as e:
        handle_ora_error(e)



@app.get("/produits")
def lister_produits():
    try:
        with get_connection() as conn:
            with conn.cursor() as cur:
                cur.execute("""
                    SELECT produit_id, nom, prix, stock, statut
                    FROM ecom_owner.produit
                    WHERE statut = 'ACCEPTE' AND stock > 0
                    ORDER BY produit_id DESC
                    FETCH FIRST 20 ROWS ONLY
                """)
                rows = cur.fetchall()
                return [
                    {"produit_id": r[0], "nom": r[1], "prix": float(r[2]),
                     "stock": r[3], "statut": r[4]}
                    for r in rows
                ]
    except oracledb.DatabaseError as e:
        handle_ora_error(e)