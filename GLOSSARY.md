# RUKK — orðasafn

Hugtökin sem RUKK notar. Notaðu þau nákvæmlega svona í kóða, prófum, skjölum og
samtölum. Skilgreiningar eingöngu — útfærslan býr í kóðanum.

| Hugtak | Í kóða | Skilgreining |
|---|---|---|
| **Fyrirtæki** | `AppSettings` | Eitt útgáfufyrirtæki: auðkenni (frá FELAG), sjálfgildi, númerakerfi og útlit. Gögn eru aðskilin milli fyrirtækja. |
| **Virkt fyrirtæki** | `activeCompanyID` | Fyrirtækið sem nýir reikningar, viðskiptavinir og kostnaður falla undir þegar annað segir ekki. |
| **Reikningur** | `Invoice` | Útgefin krafa á viðskiptavin. Ber fast útgáfufyrirtæki; breytist ekki þótt fyrirtækinu sé breytt síðar. |
| **Tilboð** | `isEstimate`, `estimateNumber` | Reikningur sem ekki hefur verið gefinn út; hefur tilboðsnúmer en ekki reikningsnúmer. |
| **Kreditreikningur** | `isCreditNote` | Reikningur sem bakfærir annan, að hluta eða öllu. |
| **Lína** | `LineItem` | Ein röð á reikningi með eigið VSK-þrep. |
| **Verkþáttur** | — (kemur úr BLIZZ) | Tímaskráning í BLIZZ; aðeins ógreiddur tími verður að línum. |
| **Staða** | `InvoiceStatus`, `CustomStatus` | Drög, Sent, Greitt, Á eftir, Endurgreitt, Hætt við — auk sérsniðinna staða. |
| **Viðskiptavinur** | `Contact` | Kaupandi; tilheyrir einu fyrirtæki. |
| **Kostnaður / kostnaðarfærsla** | `Expense` | Innkaup fyrirtækis, handskráð eða úr Bill To Book. |
| **Kvittun** | `receiptData`, `receiptNumber` | Myndin/PDF-ið á bak við kostnaðarfærslu. Sama kvittun (fyrirtæki + kvittunarnúmer) verður aldrei tvær færslur. |
| **Yfirfarið** | „Búið að yfirfara“ | Kostnaðarfærsla sem hefur verið stemmd við kvittun. |
| **VSK-þrep** | — | 0 %, 11 % eða 24 %. Reiknað á hverja línu, ekki á reikninginn í heild. |
| **VSK-tímabil** | `timabil` | Tveggja mánaða tímabil virðisaukaskattsskila. |
| **VSK-yfirlit** | `VskSummaryExporter` | JSON-samantekt eins VSK-tímabils (útgefnir reikningar og kostnaður) sem VSKIL les. |
| **Reikningayfirlit** | `ReikningayfirlitExporter` | JSON-listi allra útgefinna reikninga og kreditreikninga fyrirtækis sem BORK les (`_bork-reikningar-<kt>.json` í Sameign); skrifaður sjálfkrafa þegar gögn eru vistuð. |
| **Stöðugt auðkenni** | `vskilAudkenni` | Auðkenni raðar í VSK-yfirliti; aldrei breytt eftir að það er gefið. |
| **Sameign** | `Sameign` (FyrirtaekiKit) | Sameiginleg mappa FELAG-forritanna; þar liggja fyrirtækjaskráin og VSK-yfirlit, merkt kennitölu. |
| **FELAG-skrá** | `companies.xml` | Fyrirtækjaskráin. FELAG er eini ritill auðkennis; RUKK les og samræmir eftir kennitölu. |
| **Bill To Book** | — | iPhone-app sem skannar kvittanir og sendir þær til RUKK. |
| **Bein tenging** | `RukkLinkService` | Kvittanir beint úr síma yfir staðarnet (Bonjour/Multipeer), án pósts. |
| **Pörun** | `RukkPeerInfo` | Samþykki notanda fyrir óþekktum síma; auðkennið er munað. |
| **Staðfesting** | `RukkAck` | Svar til símans: stored / duplicate / rejected. |
| **Póstvakt** | `ExpenseMailWatcher` | Les vaktað netfang með IMAP og breytir viðhengdum kvittunum í kostnaðarfærslur. |
| **Móttaka** | `ExpenseIntake` | Sameiginlegt inngangshlið kvittana, hvort sem þær koma beint eða í pósti. |
| **Rafrænn reikningur** | `UBLInvoiceExporter` | UBL 2.1 / PEPPOL BIS 3.0 / TS-136 XML. |

## Á ensku

Enska viðmótið (`App/Localizable.xcstrings`) notar þessi heiti. Haltu þeim
föstum; nýir strengir fylgja þeim.

| Hugtak | Enska |
|---|---|
| Reikningur | Invoice |
| Tilboð | Estimate |
| Kreditreikningur | Credit note |
| Viðskiptavinur | Customer |
| Kostnaður / kostnaðarfærsla | Expense |
| Kvittun | Receipt |
| Búið að yfirfara | Reviewed |
| Póstvakt | Mail watch |
| VSK-yfirlit | VAT summary |
| Reikningayfirlit | Invoice list |
| Útskattur / Innskattur | Output VAT / Input VAT |
| Kennitala | National ID |
| Rafrænn reikningur | E-invoice |

Eiginnöfn (FELAG, VSKIL, BLIZZ, RUKK, Bill To Book, Skatturinn) eru ekki þýdd.

## Athugasemd

`AppSettings` heitir „Fyrirtæki“ í öllu viðmóti og samtölum. Nafnið í kóðanum er
sögulegt; nýr kóði og athugasemdir tala um fyrirtæki.
