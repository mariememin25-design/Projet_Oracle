import oracledb


DB_USER = "ecom_app"
DB_PASSWORD = "ChangeMe_App_2026#"
DB_DSN = "localhost:1521/ecomdb"

def get_connection():
    return oracledb.connect(user=DB_USER, password=DB_PASSWORD, dsn=DB_DSN)