# TableTap

Naročanje hrane s tablice na mizi za restavracije s ponudbo »all you can eat«. Gost na tablici izbere jedi in odda krog, osebje ga takoj vidi na svoji napravi in mu spreminja status.

Seminarska naloga pri predmetu Elektronsko in mobilno poslovanje, 2026/27.

- Specifikacija: [docs/SPECIFIKACIJA.md](docs/SPECIFIKACIJA.md)
- Platforma: Android (Flutter) + Supabase (PostgreSQL)

## Zagon

Potrebuješ Flutter 3.50 ali novejši in projekt Supabase.

1. V nadzorni plošči Supabase odpri **SQL Editor** in zaženi vsebino datoteke [supabase/schema.sql](supabase/schema.sql).
2. V **Authentication → Users** ustvari dva računa: enega za zaposlenega in enega za tablice na mizah. Zaposlenemu dodeli vlogo z ukazom na koncu datoteke `schema.sql`.
3. V **Authentication → Sign In / Providers** izklopi »Allow new users to sign up«.
4. Skopiraj `env.example.json` v `env.json` ter vpiši naslov projekta in javni ključ (**Project Settings → API Keys**).
5. Zaženi aplikacijo:

```
flutter pub get
flutter run --dart-define-from-file=env.json
```

## Struktura

| Pot | Vsebina |
|---|---|
| `lib/` | Koda aplikacije |
| `supabase/schema.sql` | Tabele, pravila RLS, funkcije `place_order`, `quota_state` in `close_session`, shramba fotografij jedi, začetni meni |
| `supabase/update.sql` | Posodobitev baze, ustvarjene s starejšo različico `schema.sql` |
| `supabase/test.sql` | Preverjanje pravil baze |
| `docs/` | Specifikacija |
