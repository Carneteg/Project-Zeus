# codex-projektstart-481

G-S Projektstartsgrind (#1624), klass C. Kodgranskaren granskar och mergar. Separat sha256-bundet drift-ja krävs. Återställ med supabase/rollback/481_projektstart.sql.

Codex bygger, Claude är reserv. Isolerad SQL-prövning och oberoende granskning före merge.

Kör efter 466. Ägaren läser zeus_projektstarthinder_481 och kvitterar en färdig,
granskad karta genom att lägga dess karta_id i zeus_kartbeslut_481. Ny version
kräver nytt beslut. Baslinjen är senaste projektanalys med status godkand.
Mätpunkten kommer från 171 med källa eller 466 med mätkontrakt.
Publicerade projekt och Zeus befintliga självdrift får kvarvarande hinder utan lås.
Rollback arkiverar befintliga kartbeslut. Hantera arkivet före ny installation.
