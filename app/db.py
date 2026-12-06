from pathlib import Path
import psycopg
from psycopg.rows import dict_row
from .config import settings

def connect():
    return psycopg.connect(settings.database_url, row_factory=dict_row)

def init_db():
    # psycopg executes one SQL statement per execute() call, so apply schema.sql
    # statement-by-statement. Behaviour of the schema itself is unchanged.
    schema = Path(__file__).with_name("schema.sql").read_text()
    statements = [part.strip() for part in schema.split(";") if part.strip()]
    with connect() as conn:
        with conn.cursor() as cur:
            for statement in statements:
                cur.execute(statement)
        conn.commit()

def money(value):
    return f"{value:.2f}"
