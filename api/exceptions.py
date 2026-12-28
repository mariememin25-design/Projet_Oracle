import oracledb
from fastapi import HTTPException

def handle_ora_error(e: oracledb.DatabaseError):
    error_obj, = e.args
    code = error_obj.code
    msg = error_obj.message

    if -20999 <= code <= -20000:
        if code in (-20050, -20060, -20071):
            raise HTTPException(status_code=403, detail=msg)
        elif code == -20062:
            raise HTTPException(status_code=409, detail=msg)
        else:
            raise HTTPException(status_code=400, detail=msg)
    raise HTTPException(status_code=500, detail=f"Erreur base de donnees: {msg}")