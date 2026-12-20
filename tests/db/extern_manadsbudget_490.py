"""Isolated PostgreSQL fixture, with no network/provider clients or live identities."""
from pathlib import Path
from extern_provbudget_488 import sql as fixture488
ROOT=Path(__file__).resolve().parents[2]
def sql():
 m=(ROOT/'supabase/migrations/490_extern_manadsbudget.sql').read_text()
 rollback=(ROOT/'supabase/rollback/490_extern_manadsbudget.sql').read_text()
 return fixture488()+m+'BEGIN;\n'+rollback+'COMMIT;\n'+m+Path(__file__).with_suffix('.sql').read_text()
if __name__=='__main__': print(sql())
