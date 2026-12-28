# TableTap: funkcionalna specifikacija

| | |
|---|---|
| **Člani** | Mark Kotnik, Ina Čas |
| **Repozitorij** | https://github.com/0xMark1e/TableTap |
| **Platforma in orodja** | Android, Flutter 3.50 (Dart 3.14) + Supabase (PostgreSQL) |
| **Različica dokumenta** | 0.8, 29. 12. 2026 |

---

## 1. Uvod

### 1.1 Namen

Restavracije s ponudbo »all you can eat« (na primer Kitajska Panda) naročila še vedno zbirajo na papirnatih listkih: gost označi jedi, natakar listek odnese v kuhinjo, gost pa ne ve, ali je bil krog sprejet. TableTap listek nadomesti s tablico na mizi. Gost na njej izbere jedi in odda krog, osebje ga v manj kot 3 sekundah vidi na svoji napravi in mu spreminja status, ki ga gost spremlja na tablici.

### 1.2 Uporabniki

| Vloga | Opis |
|---|---|
| Gost | Sedi za mizo, na kateri je tablica. Želi naročiti jedi in vedeti, v katerem stanju je vsak oddani krog. Nima svojega računa. |
| Zaposleni | Natakar ali kuhar s telefonom ali tablico. Želi videti nova naročila, jim spreminjati status, urejati meni in zaključiti mizo, ko gostje odidejo. |

### 1.3 Obseg

**Aplikacija omogoča:**

- pregled menija po šestih kategorijah na tablici,
- oddajo naročila (kroga) za mizo in sprotno spremljanje njegovega statusa,
- začetek obiska z vnosom števila gostov in zaključek mize (zaposleni na svoji napravi ali osebje na tablici mize),
- prijavo in odjavo zaposlenega z e-pošto in geslom,
- sprotni seznam naročil vseh miz in spreminjanje njihovega statusa,
- dodajanje, urejanje in brisanje jedi ter oznako »ni na voljo«,
- fotografije jedi: zaposleni jo izbere iz galerije, gost jo vidi ob jedi v meniju,
- nastavitev tablice kot naprave določene mize,
- kvoto 5 kosov na gosta in 10 minut premora, ko jo miza porabi, z odštevanjem na tablici.

**Izven obsega** (v tej različici aplikacija tega ne dela):

- plačila, računi in cene; cena obroka je fiksna in se obračuna na blagajni,
- naročanje pijače,
- registracija gostov in računi zaposlenih, ustvarjeni v aplikaciji (račune ustvari skrbnik v nadzorni plošči Supabase),
- več restavracij v isti bazi,
- urejanje seznama kategorij,
- oddaja naročila brez omrežne povezave (naročila se ne shranjujejo v čakalno vrsto),
- iOS in spletna različica.

### 1.4 Slovar pojmov

| Pojem | Pomen v tej aplikaciji |
|---|---|
| Miza | Fizična miza v restavraciji s številko od 1 do 50. |
| Naprava mize | Tablica, prijavljena z računom mize in nastavljena na eno številko mize. Prikazuje vmesnik za gosta. |
| Račun mize | Uporabniški račun brez vloge `staff`. Sme brati meni, odpreti obisk in oddati naročilo, ne sme pa spreminjati menija ali statusov. |
| Obisk | Čas od trenutka, ko gostje na tablici tapnejo »Začni naročanje«, do trenutka, ko osebje mizo zaključi. Miza ima največ en odprt obisk. |
| Krog | Eno oddano naročilo: seznam jedi s količinami, ki ga gost odda naenkrat. Obisk ima poljubno število krogov. |
| Kos | Ena enota jedi v krogu. Krog z 2 × pomladni zavitek in 1 × miso juha ima 3 kose. |
| Status | Stanje kroga: Prejeto, V pripravi, Postreženo ali Zavrnjeno. |
| Kvota | Število kosov, ki jih miza lahko naroči do premora: 5 na gosta. Porabi jo lahko v enem ali več krogih. |
| Premor | 10 minut po krogu, s katerim miza porabi kvoto. Med premorom oddaja naročila ni mogoča, po njem velja nova kvota. |

---

## 2. Funkcionalne zahteve

**Prioritete (MoSCoW):** **Must**: brez tega aplikacija nima smisla, mora delovati na zagovoru. **Should**: pomembno, naredimo, če je le mogoče. **Could**: dobrodošlo, če ostane čas. **Won't**: zavestno izpuščeno.

### US-01: Pregled menija

**Kot** gost **želim** na tablici videti jedi, razvrščene po kategorijah, **da** izberem, kaj bom naročil, brez papirnatega menija.

**Prioriteta:** Must

```gherkin
Scenario: Meni se prikaže po kategorijah
  Given obisk mize 7 je odprt in v meniju je 12 jedi v 6 kategorijah
  When gost tapne kategorijo »Sushi«
  Then se prikažejo samo jedi kategorije »Sushi« z imenom in opisom

Scenario: Kategorija brez jedi
  Given v kategoriji »Sladice« ni nobene jedi
  When gost tapne kategorijo »Sladice«
  Then se izpiše »V tej kategoriji ni jedi«

Scenario: Ni povezave ob odprtju menija
  Given tablica nima omrežne povezave
  When gost odpre meni
  Then se izpiše »Ni povezave« in gumb »Poskusi znova«
```

### US-02: Oddaja naročila

**Kot** gost **želim** izbrane jedi oddati kot en krog, **da** jih kuhinja začne pripravljati brez čakanja na natakarja.

**Prioriteta:** Must

```gherkin
Scenario: Uspešna oddaja kroga
  Given v košarici sta 2 × »Pomladni zavitek« in 1 × »Miso juha«
  When gost tapne »Oddaj naročilo«
  Then se izpiše »Naročilo oddano«, košarica se izprazni
  And krog se pojavi med »Moja naročila« s statusom »Prejeto«

Scenario: Prazna košarica
  Given košarica je prazna
  Then je gumb »Oddaj naročilo« onemogočen

Scenario: Ni povezave ob oddaji
  Given v košarici je 1 × »Miso juha« in tablica nima omrežne povezave
  When gost tapne »Oddaj naročilo«
  Then se izpiše »Ni povezave. Naročilo ni bilo oddano.«
  And košarica ostane nespremenjena
```

### US-03: Spremljanje statusa naročil

**Kot** gost **želim** videti status vsakega oddanega kroga, **da** vem, ali ga kuhinja že pripravlja.

**Prioriteta:** Must

```gherkin
Scenario: Status se spremeni brez osveževanja
  Given gost ima odprt zaslon »Moja naročila« s krogom v statusu »Prejeto«
  When zaposleni krog premakne v »V pripravi«
  Then se status na tablici v manj kot 3 s spremeni v »V pripravi«

Scenario: Še ni oddanih krogov
  Given v tem obisku še ni oddanega kroga
  When gost odpre »Moja naročila«
  Then se izpiše »Niste še oddali naročila«

Scenario: Krog je zavrnjen
  Given gost ima krog v statusu »Prejeto«
  When zaposleni krog zavrne
  Then je krog na tablici označen kot »Zavrnjeno«
```

### US-04: Začetek obiska

**Kot** gost **želim** ob prihodu vnesti število gostov in začeti naročanje, **da** lahko naročim brez pomoči osebja.

**Prioriteta:** Must

```gherkin
Scenario: Začetek novega obiska
  Given naprava mize 7 prikazuje pozdravni zaslon in miza nima odprtega obiska
  When gost nastavi število gostov na 3 in tapne »Začni naročanje«
  Then se odpre meni in zaposleni vidi mizo 7 med odprtimi mizami s 3 gosti

Scenario: Obisk je že odprt
  Given miza 7 ima odprt obisk in aplikacija na tablici je bila zaprta
  When se aplikacija znova zažene
  Then se odpre meni obstoječega obiska s prej oddanimi krogi

Scenario: Število gostov izven dovoljenega obsega
  Given pozdravni zaslon prikazuje število gostov 1
  Then je gumb za zmanjšanje onemogočen
  And pri številu gostov 12 je onemogočen gumb za povečanje
```

### US-05: Prijava

**Kot** zaposleni **želim** prijavo z e-pošto in geslom, **da** do naročil in menija ne more nihče drug.

**Prioriteta:** Must

```gherkin
Scenario: Uspešna prijava zaposlenega
  Given obstaja račun z vlogo »staff«
  When zaposleni vnese pravilno e-pošto in geslo ter tapne »Prijava«
  Then se odpre zaslon »Naročila«

Scenario: Napačno geslo
  When zaposleni vnese obstoječo e-pošto in napačno geslo
  Then se izpiše »Napačna e-pošta ali geslo« in zaslon za prijavo ostane odprt

Scenario: Prazna polja
  When zaposleni tapne »Prijava« s praznima poljema
  Then se pod poljema izpiše »Vnesi e-pošto« in »Vnesi geslo«

Scenario: Ni povezave
  Given naprava nima omrežne povezave
  When zaposleni tapne »Prijava«
  Then se izpiše »Ni povezave«

Scenario: Odjava zaposlenega
  Given zaposleni je prijavljen in gleda zaslon »Naročila«, »Meni« ali »Mize«
  When tapne gumb »Odjava« v naslovni vrstici
  Then se prikaže zaslon za prijavo
```

### US-06: Nastavitev tablice kot mize

**Kot** zaposleni **želim** tablico nastaviti na številko mize, jo zapreti ali odjaviti, **da** naročila s te tablice pridejo pod pravo mizo in da gost ne more iz vmesnika za goste.

**Prioriteta:** Must

```gherkin
Scenario: Nastavitev mize
  Given zaposleni se je na tablici prijavil z računom mize
  When izbere številko 7 in tapne »Potrdi«
  Then se prikaže pozdravni zaslon z napisom »Miza 7«
  And po ponovnem zagonu aplikacije je tablica še vedno miza 7

Scenario: Dejanja osebja zahtevajo geslo
  Given tablica prikazuje vmesnik za gosta mize 7
  When nekdo tapne »Osebje«, vnese napačno geslo računa mize in tapne »Odjava« ali »Zapri mizo«
  Then se izpiše »Napačno geslo« in vmesnik za gosta ostane odprt

Scenario: Odjava tablice
  When zaposleni tapne »Osebje«, vnese pravilno geslo računa mize in tapne »Odjava«
  Then se tablica odjavi in prikaže zaslon za prijavo

Scenario: Zapri mizo
  Given vsi krogi mize 7 so »Postreženo« ali »Zavrnjeno«
  When zaposleni tapne »Osebje«, vnese pravilno geslo računa mize in tapne »Zapri mizo«
  Then je obisk mize 7 zaključen
  And tablica prikaže zaslon »Izbira mize«

Scenario: Zapri mizo z nedokončanimi naročili
  Given miza 7 ima krog v statusu »Prejeto« ali »V pripravi«
  When zaposleni tapne »Osebje«, vnese pravilno geslo računa mize in tapne »Zapri mizo«
  Then se izpiše »Miza ima še naročila, ki niso končana« in meni mize 7 ostane odprt
```

Gumb »Osebje« je viden na pozdravnem zaslonu in na zaslonu menija. Geslo je potrebno zato, ker bi gost brez njega tablico odjavil ali z zaprtjem mize in novim obiskom obšel premor iz US-12.

### US-07: Pregled prejetih naročil

**Kot** zaposleni **želim** videti nova naročila vseh miz takoj, ko so oddana, **da** jih začnem pripravljati brez listkov.

**Prioriteta:** Must

```gherkin
Scenario: Novo naročilo se pojavi samo
  Given zaposleni ima odprt zaslon »Naročila«, zavihek »Prejeto«
  When gost na mizi 7 odda krog z 2 × »Pomladni zavitek«
  Then se v manj kot 3 s pojavi kartica »Miza 7« z uro oddaje in vrstico »2 × Pomladni zavitek«

Scenario: Ni naročil
  Given v zadnjih 24 urah ni bilo oddano nobeno naročilo
  When zaposleni odpre zaslon »Naročila«
  Then se izpiše »Ni naročil«

Scenario: Ni povezave
  Given naprava zaposlenega izgubi omrežno povezavo
  Then se na vrhu zaslona prikaže pasica »Ni povezave«
  And po vrnitvi povezave se seznam osveži v manj kot 5 s brez ponovnega zagona
```

### US-08: Sprememba statusa naročila

**Kot** zaposleni **želim** naročilu spremeniti status, **da** gost in sodelavci vedo, kaj se z njim dogaja.

**Prioriteta:** Must

```gherkin
Scenario: Naročilo gre v pripravo in je postreženo
  Given naročilo mize 7 je v statusu »Prejeto«
  When zaposleni tapne »V pripravo«
  Then se naročilo premakne v zavihek »V pripravi«
  When zaposleni tapne »Postreženo«
  Then se naročilo premakne v zavihek »Zaključeno«

Scenario: Zavrnitev naročila
  Given naročilo mize 7 je v statusu »Prejeto«
  When zaposleni tapne »Zavrni« in potrdi vprašanje »Zavrnem naročilo mize 7?«
  Then naročilo dobi status »Zavrnjeno«

Scenario: Naročilo je medtem spremenil sodelavec
  Given dva zaposlena imata odprto isto naročilo v statusu »Prejeto«
  When prvi tapne »Zavrni«, drugi pa takoj zatem »V pripravo«
  Then drugi vidi sporočilo »Naročilo je medtem spremenil nekdo drug« in naročilo ostane »Zavrnjeno«
```

### US-09: Dodajanje jedi

**Kot** zaposleni **želim** v meni dodati novo jed, **da** jo gostje lahko naročijo še isti dan.

**Prioriteta:** Must

```gherkin
Scenario: Dodana jed je vidna gostom
  Given zaposleni je na zaslonu »Meni«
  When tapne »Dodaj jed«, vnese ime »Ocvrte kozice«, izbere kategorijo »Predjedi« in tapne »Shrani«
  Then je jed na seznamu in se na tablicah pojavi v kategoriji »Predjedi« v manj kot 3 s

Scenario: Prazno ime
  When zaposleni tapne »Shrani« s praznim imenom
  Then se pod poljem izpiše »Vnesi ime jedi« in jed se ne shrani

Scenario: Predolgo ime
  When zaposleni vnaša ime
  Then polje sprejme največ 60 znakov
```

### US-10: Urejanje in odstranjevanje jedi

**Kot** zaposleni **želim** jed popraviti ali odstraniti, **da** meni ustreza temu, kar kuhinja dejansko pripravlja.

**Prioriteta:** Must

```gherkin
Scenario: Sprememba opisa
  Given v meniju je jed »Miso juha«
  When zaposleni jo odpre, spremeni opis in tapne »Shrani«
  Then je novi opis viden na seznamu in na tablicah

Scenario: Brisanje s potrditvijo
  Given v meniju je jed »Miso juha«
  When zaposleni tapne »Izbriši« in potrdi vprašanje »Izbrišem jed Miso juha?«
  Then jedi ni več v meniju

Scenario: Izbrisana jed ostane v starih naročilih
  Given krog mize 7 vsebuje 1 × »Miso juha«
  When zaposleni jed »Miso juha« izbriše iz menija
  Then krog mize 7 še vedno prikazuje vrstico »1 × Miso juha«
```

### US-11: Zaključek mize

**Kot** zaposleni **želim** zaključiti mizo, ko gostje odidejo, **da** naslednji gostje začnejo s praznim seznamom naročil.

**Prioriteta:** Must

```gherkin
Scenario: Zaključek mize
  Given miza 7 ima odprt obisk in vsi njeni krogi so »Postreženo« ali »Zavrnjeno«
  When zaposleni na zaslonu »Mize« tapne »Zaključi« in potrdi vprašanje »Zaključim mizo 7?«
  Then miza 7 izgine s seznama odprtih miz
  And tablica mize 7 v manj kot 3 s prikaže pozdravni zaslon

Scenario: Zaključek na tablici mize
  Given miza 7 ima odprt obisk in vsi njeni krogi so »Postreženo« ali »Zavrnjeno«
  When osebje na tablici mize 7 izbere »Zapri mizo« (US-06)
  Then miza 7 izgine s seznama odprtih miz

Scenario: Miza ima še odprte kroge
  Given miza 7 ima 2 kroga v statusu »Prejeto« ali »V pripravi«
  When zaposleni tapne »Zaključi«
  Then se izpiše »Miza 7 ima še 2 odprti naročili« in obisk ostane odprt

Scenario: Ni odprtih miz
  Given nobena miza nima odprtega obiska
  When zaposleni odpre zaslon »Mize«
  Then se izpiše »Ni odprtih miz«
```

### US-12: Kvota in premor

**Kot** zaposleni **želim**, da miza po 5 naročenih kosih na gosta dobi 10 minut premora, **da** kuhinja ne pripravlja hrane, ki ostane na mizi.

**Prioriteta:** Should

```gherkin
Scenario: Več krogov v okviru kvote
  Given obisk z 2 gostoma, ki je že naročil 4 kose
  When gost odda krog s 3 kosi
  Then je naročilo oddano brez premora
  And košarica kaže, da so do premora na voljo še 3 kosi

Scenario: Preveč kosov
  Given obisk z 2 gostoma, ki še ni naročil ničesar, in košarica z 10 kosi
  When gost poskusi dodati 11. kos
  Then se izpiše »Naročite lahko največ 10 kosov, nato sledi premor« in kos se ne doda

Scenario: Premor po porabljeni kvoti
  Given obisk z 2 gostoma je naročil 10 kosov
  When gost odpre zaslon menija
  Then je gumb »Oddaj naročilo« onemogočen
  And nad njim teče odštevanje »Premor: naslednje naročilo čez 9:59«

Scenario: Konec premora
  Given od kroga, s katerim je miza porabila kvoto, je minilo 10 minut
  When gost odda krog z 10 kosi
  Then je naročilo oddano
```

Med premorom gost lahko sestavlja košarico za naslednji krog. Zavrnjeni krogi se v kvoto ne štejejo.

### US-13: Jed ni na voljo

**Kot** zaposleni **želim** jed označiti kot »ni na voljo«, **da** je gostje ne naročajo, ko je zmanjka, in je ni treba brisati iz menija.

**Prioriteta:** Should

```gherkin
Scenario: Jed je označena kot »ni na voljo«
  Given jed »Sushi losos« je na voljo
  When zaposleni na zaslonu »Meni« izklopi stikalo ob jedi
  Then je jed na tablicah v manj kot 3 s siva z oznako »Ni na voljo« in je ni mogoče dodati v košarico

Scenario: Jed zmanjka, ko je že v košarici
  Given gost ima v košarici 1 × »Sushi losos«
  When zaposleni jed označi kot »ni na voljo« in gost tapne »Oddaj naročilo«
  Then se izpiše »Jed Sushi losos ni več na voljo« in naročilo se ne odda
```

### US-14: Slike jedi

**Kot** gost **želim** ob jedi videti fotografijo, **da** vem, kaj naročam, tudi če imena ne poznam.

**Prioriteta:** Could

```gherkin
Scenario: Jed s fotografijo
  Given zaposleni je jedi »Sushi losos« dodal fotografijo iz galerije
  When gost odpre kategorijo »Sushi«
  Then je ob jedi prikazana fotografija

Scenario: Jed brez fotografije
  Given jed »Miso juha« nima fotografije
  When gost odpre kategorijo »Juhe«
  Then je namesto fotografije prikazana ikona kategorije

Scenario: Zaposleni doda fotografijo
  Given zaposleni ureja jed »Sushi losos«, ki nima fotografije
  When tapne »Dodaj fotografijo«, v galeriji izbere sliko in tapne »Shrani«
  Then je fotografija ob jedi na zaslonu »Meni« in na tablicah v manj kot 3 s

Scenario: Zaposleni odstrani fotografijo
  Given jed »Sushi losos« ima fotografijo
  When zaposleni v obrazcu jedi tapne »Odstrani fotografijo« in »Shrani«
  Then je ob jedi spet ikona kategorije

Scenario: Fotografija se ne naloži
  Given tablica med prikazom menija izgubi povezavo
  When fotografije jedi ni mogoče prenesti
  Then je ob jedi prikazana ikona kategorije
```

### US-15: Klic natakarja

**Kot** gost **želim** s tablice poklicati natakarja, **da** mi ni treba mahati po restavraciji.

**Prioriteta:** Could

```gherkin
Scenario: Klic natakarja
  Given obisk mize 7 je odprt
  When gost tapne »Pokliči natakarja«
  Then zaposleni na zaslonu »Mize« ob mizi 7 vidi oznako »Kliče«

Scenario: Ponovni klic
  Given miza 7 že ima oznako »Kliče«
  When gost znova tapne »Pokliči natakarja«
  Then se izpiše »Natakar je že obveščen«
```

### Won't (zavestno izpuščeno)

- Plačila in računi: cena obroka je fiksna na gosta, obračun ostane na obstoječi blagajni restavracije.
- Naročanje pijače: pijača se plača posebej in zahteva cene, ki jih aplikacija ne vodi.
- Registracija gostov: gost aplikacijo uporablja eno uro na tablici restavracije, račun mu ne prinese ničesar.
- Potisna obvestila: zaposleni ima med izmeno aplikacijo odprto, zato zadostuje sprotno osveževanje seznama.
- iOS: restavracija kupi tablice sama, tablice z Androidom so cenejše.

---

## 3. Nefunkcionalne zahteve

| Oznaka | Kategorija | Zahteva | Kako preverimo |
|---|---|---|---|
| NFR-01 | Zmogljivost | Meni s 100 jedmi se po odprtju zaslona prikaže v manj kot 2 s na telefonu Samsung SM-S731B (Android 17) prek omrežja Wi-Fi. | V bazo vstavimo 100 jedi in merimo čas od odprtja zaslona do izrisa seznama. |
| NFR-02 | Zmogljivost | Sprememba statusa naročila ali novo naročilo je na drugi napravi vidno v manj kot 3 s. | Dve napravi ena ob drugi, štoparica, 5 ponovitev. |
| NFR-03 | Varnost (MASVS-NETWORK) | Vsa komunikacija s strežnikom poteka prek HTTPS in WSS. Nešifriran promet je onemogočen. | `AndroidManifest.xml` nima `usesCleartextTraffic="true"`; naslov strežnika se začne s `https://`. |
| NFR-04 | Varnost (MASVS-AUTH) | Brez prijave ni mogoče prebrati ali spremeniti nobenega podatka. To velja tudi za fotografije jedi: shramba je zasebna in nima javnih povezav. | `supabase/test.sql`: vloga `anon` ne vidi nobene vrstice in nobene fotografije ter ne more klicati `place_order`; shramba `dish-photos` ni javna. |
| NFR-05 | Varnost (MASVS-AUTH) | Račun mize ne more spreminjati menija ali statusov naročil niti nalagati ali brisati fotografij jedi; to sme samo račun z vlogo `staff`. Obisk se zaključi samo prek funkcije `close_session`, ki zavrne obisk z nedokončanimi krogi. Pravila veljajo na strežniku (RLS in funkcije), ne samo v vmesniku. | `supabase/test.sql`: račun brez vloge `staff` pri vstavljanju jedi, spremembi statusa in nalaganju fotografije dobi napako ali 0 spremenjenih vrstic; neposredna sprememba `ended_at` je zavrnjena za oba računa; `close_session` z nedokončanimi krogi vrne `ACTIVE_ORDERS`. |
| NFR-06 | Varnost (MASVS-STORAGE) | Aplikacija gesel ne shranjuje. Na napravi sta samo žeton seje in številka mize. V aplikaciji in repozitoriju je samo javni ključ Supabase, skrbniškega ključa (`service_role`) ni. | Pregled kode in iskanje niza `service_role` v repozitoriju. |
| NFR-07 | Dostopnost | Vse dotikalne površine so velike vsaj 48 × 48 dp. Kontrast besedila je vsaj 4,5 : 1. | Samodejni test `androidTapTargetGuideline` in `textContrastGuideline` iz paketa `flutter_test`. |
| NFR-08 | Združljivost | Aplikacija deluje na Androidu 7.0 (API 24) in novejših. Vmesnik za gosta je narejen za ležečo tablico širine vsaj 600 dp, vmesnik za zaposlenega za telefon in tablico. | `minSdk = 24` v nastavitvah gradnje; ročni test na telefonu Samsung SM-S731B (Android 17), vmesnik za gosta v ležeči legi (832 dp). |
| NFR-09 | Zanesljivost | Brez povezave aplikacija prikaže pasico »Ni povezave«, zadnji naloženi meni ostane viden, oddaja naročila je onemogočena. Po vrnitvi povezave se podatki osvežijo v manj kot 5 s brez ponovnega zagona. | Na napravi vklopimo letalski način, nato ga izklopimo. |
| NFR-10 | Celovitost podatkov | Krog in njegove postavke se shranijo v eni transakciji: v bazi ni kroga brez postavk. | `supabase/test.sql`: klic `place_order` z neveljavno postavko ne pusti vrstice v tabeli `orders`. |

### 3.1 Osebni podatki in dovoljenja

Gost ne vnaša nobenih osebnih podatkov. Aplikacija ne uporablja kamere, lokacije, stikov ali obvestil. Fotografijo jedi zaposleni izbere v sistemskem izbirniku fotografij, ki aplikaciji preda samo izbrano sliko; dovoljenja za dostop do galerije aplikacija zato ne zahteva.

| Podatek ali dovoljenje | Zakaj ga potrebujemo | Kdaj ga zahtevamo | Kje je shranjen |
|---|---|---|---|
| E-pošta zaposlenega | Prijava v aplikacijo | Ob prijavi | Supabase Auth (strežnik) |
| Geslo zaposlenega | Prijava v aplikacijo | Ob prijavi | Supabase Auth, samo kot zgoščena vrednost; na napravi se ne shrani |
| Žeton seje | Uporabnik ostane prijavljen po ponovnem zagonu | Nastane ob prijavi | Na napravi (`shared_preferences`) |
| Fotografija jedi | Gost vidi, kaj naroča | Ko jo zaposleni izbere v obrazcu jedi | Supabase Storage (strežnik), zasebna shramba `dish-photos`; pomanjšana na največ 800 × 800 točk |
| Dovoljenje `INTERNET` | Povezava s strežnikom | Ob namestitvi, brez vprašanja uporabniku (običajno dovoljenje) | — |

---

## 4. Uporabniški vmesnik

### 4.1 Tok zaslonov

```mermaid
flowchart TD
    P[Prijava] -->|račun z vlogo staff| N[Naročila]
    P -->|račun mize| I[Izbira mize]
    I -->|Potrdi| D[Pozdravni zaslon]
    D -->|Začni naročanje| M[Meni in košarica]
    M -->|Moja naročila| O[Moja naročila]
    O -->|Nazaj| M
    M -->|zaposleni zaključi mizo| D
    D -->|Osebje, geslo, Odjava| P
    M -->|Osebje, geslo, Odjava| P
    D -->|Osebje, geslo, Zapri mizo| I
    M -->|Osebje, geslo, Zapri mizo| I
    I -->|Odjava| P
    N <-->|spodnja navigacija| U[Meni: urejanje]
    N <-->|spodnja navigacija| Z[Mize]
    U -->|Dodaj jed ali tap na jed| F[Obrazec jedi]
    F -->|Shrani| U
    N -->|Odjava| P
    U -->|Odjava| P
    Z -->|Odjava| P
```

### 4.2 Zasloni

Skice so žični modeli, narisani po izdelanih zaslonih (vir: `docs/img/skice.html`). Vmesnik za gosta je v ležeči legi, vmesnik za zaposlenega v pokončni.

#### Prijava

<img src="img/prijava.png" alt="Skica zaslona Prijava" width="250">

Vnos e-pošte in gesla. Glede na vlogo računa se odpre vmesnik za zaposlenega ali izbira mize. **Pokriva:** US-05

#### Izbira mize

<img src="img/izbira-mize.png" alt="Skica zaslona Izbira mize" width="640">

Zaposleni izbere številko mize (1–50) in potrdi. **Pokriva:** US-06

#### Pozdravni zaslon

<img src="img/pozdravni-zaslon.png" alt="Skica zaslona Pozdravni zaslon" width="640">

Napis »Miza N«, izbira števila gostov (1–12) in gumb »Začni naročanje«. Gumb »Osebje« v naslovni vrstici odpre vnos gesla računa mize z dejanjema »Zapri mizo« in »Odjava«. **Pokriva:** US-04, US-06

Okno »Osebje«, ki ga odpre gumb »Osebje« na pozdravnem zaslonu in na zaslonu menija:

<img src="img/okno-osebje.png" alt="Skica zaslona Okno Osebje" width="640">

#### Meni in košarica

<img src="img/meni.png" alt="Skica zaslona Meni in košarica" width="640">

Levo kategorije, na sredini jedi izbrane kategorije s fotografijo (ali ikono kategorije, če je jed nima) in gumboma za količino, desno košarica z gumbom »Oddaj naročilo«. Košarica kaže, koliko kosov je do premora še na voljo, med premorom pa odštevanje do naslednjega naročila. V naslovni vrstici sta gumba »Moja naročila« in »Osebje«. **Pokriva:** US-01, US-02, US-06, US-11, US-12, US-13, US-14

#### Moja naročila

<img src="img/moja-narocila.png" alt="Skica zaslona Moja naročila" width="640">

Seznam krogov tega obiska, najnovejši zgoraj, z uro, postavkami in statusom. **Pokriva:** US-03

#### Naročila

<img src="img/narocila.png" alt="Skica zaslona Naročila" width="250">

Zavihki »Prejeto«, »V pripravi« in »Zaključeno«. Vsako naročilo je kartica s številko mize, uro, postavkami in gumbi za spremembo statusa. V naslovni vrstici tega zaslona ter zaslonov »Meni: urejanje« in »Mize« je gumb »Odjava«. **Pokriva:** US-05, US-07, US-08

#### Meni: urejanje

<img src="img/meni-urejanje.png" alt="Skica zaslona Meni: urejanje" width="250">

Seznam vseh jedi po kategorijah s fotografijo ali ikono kategorije, stikalom »na voljo« in gumbom »Dodaj jed«. **Pokriva:** US-09, US-10, US-13, US-14

#### Obrazec jedi

<img src="img/obrazec-jedi.png" alt="Skica zaslona Obrazec jedi" width="250">

Ime, opis, kategorija in fotografija z gumboma »Dodaj fotografijo« (pri jedi s fotografijo »Zamenjaj fotografijo«) in »Odstrani fotografijo«; spodaj gumba »Shrani« in »Izbriši«. Izbrana fotografija se naloži šele ob tapu na »Shrani«. **Pokriva:** US-09, US-10, US-14

#### Mize

<img src="img/mize.png" alt="Skica zaslona Mize" width="250">

Seznam miz z odprtim obiskom: številka mize, število gostov, ura začetka, gumb »Zaključi«. **Pokriva:** US-11

---

## 5. Arhitektura

### 5.1 Kontekst (C4, raven 1)

```mermaid
flowchart TB
    G([Gost]) -->|pregleduje meni, oddaja kroge, spremlja status| APP[TableTap<br/>mobilna aplikacija za Android]
    Z([Zaposleni]) -->|sprejema naročila, ureja meni, zaključuje mize| APP
    APP -->|HTTPS / JSON in WSS| SB[Supabase<br/>prijava, baza, sprotno obveščanje, fotografije]
```

### 5.2 Vsebniki (C4, raven 2)

Lastnega strežnika nimamo. Zaledje je gostovana storitev Supabase; poslovna pravila, ki morajo veljati ne glede na odjemalca (pravice vlog, kvota in premor, transakcijska oddaja, zaključek obiska), so zapisana v bazi kot pravila RLS in funkcije `place_order`, `quota_state` in `close_session` v datoteki `supabase/schema.sql`. Ista datoteka ustvari shrambo fotografij in njena pravila.

```mermaid
flowchart LR
    APP[TableTap<br/>Flutter, Android] -->|HTTPS / JSON| AUTH[Supabase Auth<br/>prijava, žetoni JWT]
    APP -->|HTTPS / JSON| REST[Supabase Data API<br/>PostgREST]
    APP -->|WSS| RT[Supabase Realtime<br/>obvestila o spremembah]
    APP -->|HTTPS| STG[Supabase Storage<br/>fotografije jedi]
    REST --> DB[(PostgreSQL<br/>tabele, RLS, funkcije)]
    RT --> DB
    AUTH --> DB
    STG -->|pravila RLS| DB
    APP --> LDB[(shared_preferences<br/>žeton seje, številka mize)]
```

### 5.3 Plasti aplikacije

```mermaid
flowchart LR
    UI[Zasloni<br/>lib/customer, lib/staff] --> ST[Stanje<br/>ChangeNotifier, StreamBuilder]
    ST --> R[Repozitorij<br/>lib/repository.dart]
    R --> L[(Lokalni vir<br/>shared_preferences)]
    R --> N[Oddaljeni vir<br/>supabase_flutter]
```

Zasloni so gradniki Flutter s knjižnico `material_ui` (Material 3). Stanje zaslona držita vgrajena `ChangeNotifier` (košarica) in `StreamBuilder` (seznami, ki se osvežujejo sproti); dodatne knjižnice za upravljanje stanja ne uporabljamo. Repozitorij je en razred, ki skrije vse klice na strežnik in zaslonom vrača modele iz `lib/models.dart`. Oddaljeni vir je paket `supabase_flutter` (prijava, poizvedbe, klic funkcije, sprotni tokovi, shramba fotografij), lokalni vir je `shared_preferences` (številka mize). Fotografijo iz galerije izbere in pomanjša vtičnik `image_picker`.

---

## 6. Podatkovni model

```mermaid
erDiagram
    TABLE_SESSIONS ||--o{ ORDERS : "ima kroge"
    ORDERS ||--|{ ORDER_ITEMS : "vsebuje"
    MENU_ITEMS |o--o{ ORDER_ITEMS : "je naročena kot"
    MENU_ITEMS {
        bigint id PK
        text name
        text description
        text category
        boolean available
        text image_path
        timestamptz created_at
    }
    TABLE_SESSIONS {
        uuid id PK
        int table_number
        int guests
        timestamptz started_at
        timestamptz ended_at
    }
    ORDERS {
        bigint id PK
        uuid session_id FK
        text status
        timestamptz created_at
    }
    ORDER_ITEMS {
        bigint id PK
        bigint order_id FK
        bigint menu_item_id FK
        text name
        int quantity
    }
```

### menu_items (jed)

| Atribut | Tip | Obvezen | Opis |
|---|---|---|---|
| id | bigint | da | Primarni ključ, določi ga baza. |
| name | text | da | Ime jedi, 1–60 znakov. |
| description | text | da | Opis, največ 200 znakov; privzeto prazen. |
| category | text | da | Ena od vrednosti `predjedi`, `juhe`, `sushi`, `glavne_jedi`, `priloge`, `sladice`. |
| available | boolean | da | `false` pomeni »ni na voljo«; privzeto `true`. |
| image_path | text | ne | Ime datoteke fotografije v shrambi `dish-photos`; prazno, če jed nima fotografije. |
| created_at | timestamptz | da | Čas vnosa. |

### table_sessions (obisk)

| Atribut | Tip | Obvezen | Opis |
|---|---|---|---|
| id | uuid | da | Primarni ključ, določi ga baza. |
| table_number | int | da | Številka mize, 1–50. Edinstveni indeks dovoli največ en odprt obisk na mizo. |
| guests | int | da | Število gostov, 1–12. |
| started_at | timestamptz | da | Začetek obiska. |
| ended_at | timestamptz | ne | Čas zaključka; prazno, dokler je obisk odprt. Nastavi ga samo funkcija `close_session`. |

### orders (krog)

| Atribut | Tip | Obvezen | Opis |
|---|---|---|---|
| id | bigint | da | Primarni ključ, določi ga baza. |
| session_id | uuid | da | Obisk, ki mu krog pripada. |
| status | text | da | `received`, `preparing`, `served` ali `cancelled`; privzeto `received`. |
| created_at | timestamptz | da | Čas oddaje. |

### order_items (postavka kroga)

| Atribut | Tip | Obvezen | Opis |
|---|---|---|---|
| id | bigint | da | Primarni ključ, določi ga baza. |
| order_id | bigint | da | Krog, ki mu postavka pripada. |
| menu_item_id | bigint | ne | Naročena jed; prazno, če je bila jed pozneje izbrisana iz menija. |
| name | text | da | Kopija imena jedi ob oddaji, da krog ostane berljiv po spremembi ali izbrisu jedi. |
| quantity | int | da | Število kosov, 1–20. |

**Hramba:** vsi podatki so samo na strežniku (Supabase PostgreSQL). Fotografije jedi so datoteke v zasebni shrambi `dish-photos` storitve Supabase Storage (JPG ali PNG, največ 2 MB); v tabeli `menu_items` je samo ime datoteke. Na napravi sta shranjena samo žeton seje in številka mize; meni in naročila so v pomnilniku, dokler je aplikacija odprta. Ker je strežnik edini vir, konfliktov med lokalno in oddaljeno kopijo ni. Uporabniški računi so v shemi `auth` storitve Supabase; aplikacija iz njih bere samo e-pošto in vlogo (`app_metadata.role`).

---

## 7. Zunanji vmesniki

### 7.1 Supabase

| | |
|---|---|
| **Namen** | Prijava, branje in pisanje podatkov, sprotna obvestila o spremembah, shramba fotografij jedi. |
| **Dokumentacija** | https://supabase.com/docs/reference/dart/introduction |
| **Avtentikacija** | Javni ključ projekta v glavi `apikey` in žeton JWT prijavljenega uporabnika v glavi `Authorization`. |
| **Omejitve** | Brezplačni paket: 500 MB baze, 1 GB shrambe datotek, 200 sočasnih povezav Realtime; projekt se po 7 dneh brez prometa začasno ustavi. |

Aplikacija kliče Supabase prek paketa `supabase_flutter`. Najpomembnejši klic je oddaja kroga.

**Zahteva:**

```http
POST https://<projekt>.supabase.co/rest/v1/rpc/place_order
apikey: <javni ključ>
Authorization: Bearer <žeton seje>
Content-Type: application/json

{
  "p_session_id": "7b0c1c0e-5d5f-4a57-9a51-0c6f6f1f3a10",
  "p_items": [
    { "menu_item_id": 12, "quantity": 2 },
    { "menu_item_id": 5, "quantity": 1 }
  ]
}
```

**Odgovor** (številka novega kroga):

```json
42
```

**Napake:** funkcija ob kršitvi pravila vrne HTTP 400 s kodo v polju `message`, aplikacija kodo prevede v sporočilo.

| `message` | `details` | Sporočilo v aplikaciji |
|---|---|---|
| `EMPTY_ORDER` | — | gumb »Oddaj naročilo« je onemogočen, do klica ne pride |
| `SESSION_CLOSED` | — | »Obisk je zaključen« in vrnitev na pozdravni zaslon |
| `BAD_QUANTITY` | — | »Neveljavna količina« |
| `ITEM_UNAVAILABLE` | ime jedi | »Jed ‹ime› ni več na voljo« |
| `ROUND_LIMIT` | število kosov, ki so do premora še na voljo | »Naročite lahko največ ‹n› kosov, nato sledi premor« |
| `COOLDOWN` | preostale sekunde premora | »Premor: naslednje naročilo lahko oddate čez ‹n› min« |

Ob prekoračenem času ali brez povezave aplikacija izpiše »Ni povezave. Naročilo ni bilo oddano.« in košarico pusti nespremenjeno. Ob napaki 401 (žeton je potekel in ga ni mogoče obnoviti) aplikacija prikaže zaslon za prijavo.

Aplikacija kliče še dve funkciji baze, obe z enim parametrom `p_session_id`:

| Funkcija | Kdaj jo aplikacija kliče | Odgovor | Napake |
|---|---|---|---|
| `quota_state` | Tablica ob odprtju menija, po vsaki spremembi krogov obiska in ob izteku premora. | `used` (kosi, naročeni od zadnjega premora), `quota` (kvota obiska), `wait_seconds` (preostanek premora; 0, če premora ni) | — |
| `close_session` | Zaposleni na zaslonu »Mize« (»Zaključi«) in osebje na tablici (»Zapri mizo«). | brez vsebine | `SESSION_CLOSED`: obisk je že zaključen, aplikacija to šteje za uspeh. `ACTIVE_ORDERS` s številom nedokončanih krogov v `details`: »Miza ima še naročila, ki niso končana«. |

**Fotografije jedi** so v zasebni shrambi `dish-photos` storitve Supabase Storage. Zahteve imajo enaki glavi `apikey` in `Authorization` kot zgoraj; pravila RLS na tabeli `storage.objects` določajo, kdo sme kaj.

| Dejanje | Zahteva | Kdo sme |
|---|---|---|
| Nalaganje | `POST /storage/v1/object/dish-photos/<ime>` z vsebino slike | zaposleni |
| Prikaz | `GET /storage/v1/object/authenticated/dish-photos/<ime>` | vsak prijavljen račun |
| Brisanje | `DELETE /storage/v1/object/dish-photos` z imeni datotek v telesu | zaposleni |

Ime datoteke je čas nalaganja v milisekundah s končnico `.jpg` ali `.png` (na primer `1798543200000.jpg`). Zamenjana fotografija dobi novo ime, zato naprave ne pokažejo stare iz predpomnilnika; staro datoteko aplikacija izbriše, ko je jed shranjena.

**Napake:** na datoteko, večjo od 2 MB, strežnik odgovori s kodo 413 in aplikacija izpiše »Fotografija je prevelika (največ 2 MB)«. Ob drugi zavrnitvi izpiše »Fotografija ni shranjena: ‹sporočilo strežnika›«, brez odgovora strežnika pa »Ni povezave«; jed se v teh primerih ne shrani in obrazec ostane odprt. Če se fotografija pri prikazu ne naloži, je ob jedi ikona kategorije.

### API-ji naprave

Aplikacija ne uporablja nobenega API-ja naprave, ki zahteva dovoljenje med delovanjem.

| API | Dovoljenje | Za kaj |
|---|---|---|
| Omrežje | `INTERNET` | Povezava s Supabase. |
| Sistemski izbirnik fotografij (Photo Picker) | brez | Zaposleni izbere fotografijo jedi. Izbirnik teče zunaj aplikacije in ji preda samo izbrano sliko. |

---

## 8. Dinamika

### 8.1 Oddaja kroga

```mermaid
sequenceDiagram
    actor G as Gost
    participant A as Aplikacija (tablica)
    participant S as Supabase
    participant Z as Aplikacija (zaposleni)
    G->>A: tapne »Oddaj naročilo«
    A->>S: rpc place_order(obisk, postavke)
    alt pravila izpolnjena
        S->>S: transakcija: vstavi krog in postavke
        S-->>A: številka kroga
        A-->>G: »Naročilo oddano«, košarica prazna
        S-->>Z: Realtime: nova vrstica v orders
        Z->>S: preberi naročila s postavkami
        S-->>Z: seznam naročil
    else kršeno pravilo (npr. COOLDOWN)
        S-->>A: 400, koda napake
        A-->>G: sporočilo, košarica ostane
    else ni povezave
        A-->>G: »Ni povezave. Naročilo ni bilo oddano.«
    end
```

### 8.2 Prijava

```mermaid
sequenceDiagram
    actor Z as Zaposleni
    participant A as Aplikacija
    participant S as Supabase Auth
    Z->>A: vnese e-pošto in geslo, tapne »Prijava«
    A->>S: signInWithPassword
    alt pravilni podatki
        S-->>A: žeton JWT z vlogo
        A->>A: shrani žeton seje
        alt vloga staff
            A-->>Z: zaslon »Naročila«
        else račun mize
            A-->>Z: zaslon »Izbira mize«
        end
    else napačni podatki
        S-->>A: 400 invalid_credentials
        A-->>Z: »Napačna e-pošta ali geslo«
    else ni povezave
        A-->>Z: »Ni povezave«
    end
```

### 8.3 Stanja: krog in obisk

**Krog** (stolpec `orders.status`):

```mermaid
stateDiagram-v2
    state "Prejeto" as R
    state "V pripravi" as P
    state "Postreženo" as S
    state "Zavrnjeno" as C
    [*] --> R : gost odda krog
    R --> P : zaposleni tapne »V pripravo«
    P --> S : zaposleni tapne »Postreženo«
    R --> C : zaposleni tapne »Zavrni«
    S --> [*]
    C --> [*]
```

Spremembo statusa aplikacija pošlje s pogojem na trenutni status (`update … where id = ? and status = ?`). Če vrstica medtem ni več v pričakovanem statusu, se ne spremeni nič in zaposleni vidi sporočilo iz US-08.

**Obisk** (odprt, dokler je `table_sessions.ended_at` prazen):

```mermaid
stateDiagram-v2
    state "Odprt" as O
    state "Zaključen" as Z
    [*] --> O : gost tapne »Začni naročanje«
    O --> Z : osebje tapne »Zaključi« ali »Zapri mizo« in ni odprtih krogov
    Z --> [*]
```

Zaključek izvede funkcija `close_session`, ki ob krogih v statusu »Prejeto« ali »V pripravi« vrne `ACTIVE_ORDERS`. Neposredna sprememba `ended_at` ni dovoljena nobenemu računu.

### 8.4 Algoritem: kvota in premor

- **Vhod:** število gostov obiska `g` (celo število, 1–12); nezavrnjeni krogi obiska po času oddaje, vsak s časom `tᵢ` in številom kosov `kᵢ`; količine postavk novega kroga `q₁ … qₙ` (cela števila, kosi); trenutni čas strežnika `t`.
- **Izhod:** krog je sprejet ali zavrnjen s kodo `ROUND_LIMIT` oziroma `COOLDOWN`. Za prikaz na tablici še trojica: porabljeni kosi, kvota in preostanek premora v sekundah.
- **Pravilo:**

  ```text
  kvota      = g × 5
  porabljeno = 0
  konec      = ni premora

  za vsak nezavrnjen krog (tᵢ, kᵢ) po času oddaje:
      če je premor in tᵢ ≥ konec:     porabljeno = 0, konec = ni premora
      porabljeno = porabljeno + kᵢ
      če porabljeno ≥ kvota:          konec = tᵢ + 10 min
  če je premor in t ≥ konec:          porabljeno = 0, konec = ni premora

  kosi = q₁ + … + qₙ
  če je premor:                       zavrni COOLDOWN (details = konec − t v sekundah)
  če porabljeno + kosi > kvota:       zavrni ROUND_LIMIT (details = kvota − porabljeno)
  sicer:                              sprejmi
  ```

- **Robni primeri:** kvoto lahko miza porabi v enem krogu ali v več krogih; krog, ki bi kvoto presegel, je zavrnjen v celoti; zavrnjeni krogi se ne štejejo, zato premora ni več, če zaposleni zavrne krog, ki ga je sprožil; prazen krog je zavrnjen z `EMPTY_ORDER`; količina manjša od 1 ali večja od 20 je zavrnjena z `BAD_QUANTITY`. Pravilo se izvaja na strežniku v funkciji `quota_state`, ki jo kliče `place_order`. Aplikacija isto funkcijo kliče za prikaz preostanka in odštevanja, omejitev kosov pa dodatno preveri že ob dodajanju v košarico.
- **Primer:** obisk z 2 gostoma, kvota 2 × 5 = 10 kosov. Ob 18:02 gost odda 4 × sushi losos: sprejeto, do premora je na voljo še 6 kosov. Ob 18:05 poskusi oddati 7 kosov: `ROUND_LIMIT` (6) in sporočilo »Naročite lahko največ 6 kosov, nato sledi premor«. Ob 18:06 odda 6 × pomladni zavitek: sprejeto, kvota je porabljena in premor traja do 18:16. Ob 18:11 poskusi oddati nov krog: `COOLDOWN` z vrednostjo 300 in sporočilo »Premor: naslednje naročilo lahko oddate čez 5 min«. Ob 18:16 velja nova kvota 10 kosov.

---

## 9. Sledljivost

| Zgodba | Prioriteta | Zasloni | Preverjanje | Stanje |
|---|---|---|---|---|
| US-01 Pregled menija | Must | Meni in košarica | ročni test po scenarijih | v delu: zaslon izdelan, na napravi še nepreverjen |
| US-02 Oddaja naročila | Must | Meni in košarica | avtomatski test `test/customer_test.dart` (sporočila napak); ročni test po scenarijih; `supabase/test.sql` | v delu: oddaja izdelana, na napravi še nepreverjena |
| US-03 Spremljanje statusa | Must | Moja naročila | ročni test z dvema napravama | v delu: zaslon izdelan, na napravi še nepreverjen |
| US-04 Začetek obiska | Must | Pozdravni zaslon | avtomatski test `test/customer_test.dart` (število gostov); ročni test po scenarijih | v delu: zaslon izdelan, na napravi še nepreverjen |
| US-05 Prijava | Must | Prijava, Naročila, Meni: urejanje, Mize | avtomatski test `test/login_test.dart` (prazna polja, sporočila napak); ročni test po scenarijih | v delu: prijava in odjava izdelani, na napravi še nepreverjeni v celoti |
| US-06 Nastavitev tablice kot mize | Must | Izbira mize, Pozdravni zaslon, Meni in košarica | avtomatska testa `test/login_test.dart` (izbira številke) in `test/customer_test.dart` (okno »Osebje«); `supabase/test.sql` (`close_session`); ročni test po scenarijih | v delu: izbira mize, »Zapri mizo« in »Odjava« z geslom izdelani, na napravi še nepreverjeni v celoti |
| US-07 Pregled prejetih naročil | Must | Naročila | avtomatski test `test/staff_test.dart` (pasica »Ni povezave« in ponovna povezava); ročni test z dvema napravama | v delu: zaslon izdelan, na napravi še nepreverjen |
| US-08 Sprememba statusa | Must | Naročila | ročni test z dvema napravama | v delu: zaslon izdelan, na napravi še nepreverjen |
| US-09 Dodajanje jedi | Must | Meni: urejanje, Obrazec jedi | avtomatski test `test/staff_test.dart` (prazno ime, dolžina imena); ročni test po scenarijih | v delu: zaslon izdelan, na napravi še nepreverjen |
| US-10 Urejanje in odstranjevanje jedi | Must | Meni: urejanje, Obrazec jedi | ročni test po scenarijih; `supabase/test.sql` | v delu: zaslon izdelan, na napravi še nepreverjen |
| US-11 Zaključek mize | Must | Mize, Meni in košarica | avtomatski test `test/staff_test.dart` (sporočilo o odprtih naročilih); `supabase/test.sql` (`close_session`); ročni test z dvema napravama | v delu: zaslon izdelan, na napravi še nepreverjen |
| US-12 Kvota in premor | Should | Meni in košarica | `supabase/test.sql` (`quota_state`, `place_order`); avtomatski test `test/customer_test.dart` (košarica, sporočila, odštevanje) | v delu: izdelano, na napravi še nepreverjeno |
| US-13 Jed ni na voljo | Should | Meni: urejanje, Meni in košarica | ročni test z dvema napravama; `supabase/test.sql` | v delu: izdelano, na napravi še nepreverjeno |
| US-14 Slike jedi | Could | Obrazec jedi, Meni: urejanje, Meni in košarica | avtomatski test `test/staff_test.dart` (ikona kategorije, obrazec, sporočila napak); `supabase/test.sql` (pravila shrambe); ročni test po scenarijih | narejeno: dodajanje in prikaz preverjena na telefonu (29. 12. 2026) |
| US-15 Klic natakarja | Could | Meni in košarica, Mize | ročni test | načrtovano |

---

## 10. Zgodovina sprememb

| Različica | Datum | Spremembe |
|---|---|---|
| 0.1 | 13. 12. 2026 | Prva različica: uvod, zgodbe US-01 do US-15, nefunkcionalne zahteve, arhitektura, podatkovni model, vmesnik Supabase, diagrami. Skice zaslonov še manjkajo. |
| 0.2 | 13. 12. 2026 | Sledljivost: US-05 in US-06 v delu (ogrodje aplikacije, prijava, izbira mize). Shema baze in `supabase/test.sql` sta v repozitoriju. |
| 0.3 | 13. 12. 2026 | Sledljivost: vmesnik za gosta izdelan (US-01 do US-04, US-12 in tablični del US-13), dodan `test/customer_test.dart`. Projekt Supabase je ustvarjen, shema je nameščena in javna registracija izklopljena. |
| 0.4 | 13. 12. 2026 | Sledljivost: vmesnik za zaposlenega izdelan (US-07 do US-11 in stikalo »na voljo« iz US-13), dodan `test/staff_test.dart`. Vse zgodbe Must in Should so izdelane, preverjanje na napravi še sledi. |
| 0.5 | 13. 12. 2026 | US-12 spremenjena: namesto premora po vsakem krogu velja kvota 5 kosov na gosta in 10 minut premora, ko jo miza porabi; tablica kaže preostanek kvote in odštevanje (funkcija `quota_state`, poglavje 8.4). US-06: namesto dolgega pritiska viden gumb »Osebje« z dejanjema »Zapri mizo« in »Odjava«, oboje z geslom računa mize. US-05: odjava na vseh zaslonih zaposlenega. US-11 in NFR-05: obisk zaključi samo funkcija `close_session`. Dodan `supabase/update.sql` za posodobitev obstoječe baze. NFR-01, NFR-08 in NFR-09: preverjanje na telefonu namesto na emulatorju. |
| 0.6 | 14. 12. 2026 | Dodane skice vseh zaslonov in okna »Osebje« (`docs/img/`). |
| 0.7 | 29. 12. 2026 | US-14 izdelana: fotografije jedi v zasebni shrambi Supabase Storage (`dish-photos`), stolpec `image_path`, izbira fotografije v obrazcu jedi, prikaz v meniju gosta in zaposlenega. Dopolnjeni NFR-04 in NFR-05, poglavja 3.1, 4.2, 5, 6 in 7.1 ter skice zaslonov »Meni in košarica«, »Meni: urejanje« in »Obrazec jedi«. `supabase/update.sql` doda tudi shrambo fotografij. |
| 0.8 | 29. 12. 2026 | Sledljivost: US-14 preverjena na telefonu (dodajanje in prikaz fotografije jedi). |

---

## Kontrolni seznam pred oddajo

- [x] Dokument je v repozitoriju kot `docs/SPECIFIKACIJA.md`, repozitorij je javen, `README.md` kaže nanj.
- [x] Uvod ima vloge, obseg in seznam »izven obsega«.
- [x] Vsaka zgodba ima oznako, del »da …«, prioriteto MoSCoW in vsaj dva scenarija Given / When / Then.
- [x] Nefunkcionalne zahteve so merljive in vključujejo varnost, zasebnost in dovoljenja.
- [x] Vsak zaslon ima skico in seznam zgodb, ki jih pokriva.
- [x] Diagram konteksta C4 in diagram plasti aplikacije. Diagram vsebnikov, če ima aplikacija strežnik ali zunanje storitve.
- [x] Podatkovni model (ER diagram ali shema dokumentov) in tabela atributov za vsako entiteto. Jasno je, kje so podatki shranjeni.
- [x] Vsak zunanji API ima primer zahteve in odgovora ter opis napak.
- [x] Vsaj en sekvenčni diagram, z oddaljenimi podatki vsaj dva. Diagram stanj za objekte s statusi, algoritmi z vhodom, izhodom, pravilom in primerom.
- [x] Razdelki »(če velja)«, ki jih aplikacija nima, imajo en stavek, zakaj ne.
- [x] Tabela sledljivosti je posodobljena s trenutnim stanjem aplikacije.
- [x] Diagrami se na GitHubu pravilno izrišejo.
