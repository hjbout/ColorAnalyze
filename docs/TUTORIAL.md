#  ColorAnalyze in 10 minuten

> De schermafbeeldingen in deze handleiding tonen nog de vorige indeling, met de tabs Harmony en Grading.

Van foto naar een startpunt voor color grading in DxO PhotoLab, met de meegeleverde voorbeeldfoto [`voorbeeldfoto.jpg`](voorbeeldfoto.jpg): een avond aan een meer, met een klein rood bootje en een figuur in een gele jas. (Een getekende illustratie, geen echte foto; het gaat om de kleuren.)

## 1. Open de foto en schrijf je intentie op

Start de app (`build/ColorAnalyze.app`, zie de README) en open de foto met **⌘O** of sleep hem in het venster. Vul meteen in de tab **Look** het veld **Intention** in, vóór je naar de kleuren kijkt: *Rustige, warme avond*. De harmonie die je straks kiest moet dát gevoel dienen, niet andersom. Woorden als *rustig*, *dramatisch* of *kleurrijk* vertaalt de app ook naar de contrasten die de foto moeten dragen (stap 4b).

![Na het openen](img/stap1-start.png)

Wat je ziet:

- **Links** de foto met genummerde markers op de uitgesproken kleuren.
- **Midden** de lijst: hex, RGB, HSL, aandeel in de foto, het DxO-kanaal (bijv. *Blue*, *Orange*) en het toonbereik (Shadows / Midtones / Highlights).
- **Rechts** het kleurwiel met dezelfde markers, de huidtintlijn en een helderheidsbalk. Daaronder drie tabs, van links naar rechts in de volgorde waarin je werkt: **Prepare** (is de foto klaar voor kleur: witbalans, toon, onderwerp), **Look** (wat moet het worden: intentie, harmonie, stijl, sterkte) en **PhotoLab** (alle waarden die je in PhotoLab invult). Elk onderdeel is één regel met een oordeel, zoals *Tone: Good*; klik erop voor de cijfers en de uitleg.

## 2. Controleer wat de analyse mist

De analyse kiest standaard de **uitgesproken** kleuren van de foto (*Distinctive* in de toolbar, naast **Colors**): eerst de sterkste kleur, daarna telkens de levendigste kleur met een andere tint, ook als die maar een klein deel van de foto beslaat. Op de voorbeeldfoto vindt hij zo het oranje, het blauw, de gele jas, het paars en het rode bootje. Zijn de tinten op, dan vult de app aan met de grootste kleurvlakken. De grading houdt in deze stand ook rekening met grijzen die geen marker hebben, zodat die geen kleurzweem krijgen.

Wil je juist weten wat de foto qua oppervlak domineert, kies dan **Area**. Dat levert hier vooral blauwtinten op: **oppervlak ≠ belang**. Alleen in die stand werkt **Accents**: zet die op 1 à 2 en de app houdt plekken vrij voor opvallende kleine kleuren (met ★ in de lijst). Wil je het zelf bepalen, ga dan verder met stap 3.

## 3. Corrigeer de markers

- **Slepen**: pak een marker en zet hem op een ander deel van de foto; wiel en lijst volgen direct.
- **Suggest Marker** (de toverstaf in de toolbar, ⌥⌘M) voegt een marker toe op de kleur die nog geen marker heeft. Op de voorbeeldfoto vind je zo met een paar keer klikken de donkere oever, de oranje gloed, de gele jas en het rode bootje.
- **Dubbelklik** op de foto voegt een marker toe. **Selecteren + de min-knop (toolbar)** of het prullenbakje in de kleurenlijst verwijdert er een (op de foto: rechtsklik ▸ *Remove Marker*).
- **Inzoomen voor precisie**: ⌘-scroll of knijp (pinch) op de plek waar je wilt zijn, scroll of sleep om te verplaatsen, **⌘0** is weer de hele foto. Bij een geselecteerde marker toont een ring het gebied waarover de kleur wordt gemiddeld, met een stip op de exacte plek.

Voor de voorbeeldfoto: zoom in op het bootje, dubbelklik op de gele jas (marker 5) en op de rode romp (marker 6). Met **Sample size** (bij de geselecteerde kleur, 0,3–5 %, dubbelklik zet terug) bepaal je over hoeveel van de omgeving de kleur wordt gemiddeld: klein voor een klein detail als de jas, groter voor een korrelig vlak; het gestippelde rondje op de ingezoomde foto toont het gebied. Selecteer een marker en je ziet de **regio** van die kleur oplichten (hier de romp: 0,5 % van de foto) — handig om te zien waar een DxO-lokale aanpassing moet komen.

![Ingezoomd op het bootje](img/stap2-zoom.png)

Zoom daarna terug (⌘0), verwijder de dubbele blauwen en zet een marker op de zon (marker 7). Resultaat: de blauwe schaduwen, het warme huidtint-achtige wolkenoranje, de gele jas, het rode bootje en de zon staan nu allemaal in het palet.

![Na het corrigeren](img/stap3-resultaat.png)

## 4. Lees het wiel en de harmonie

- In de tab **Look** kiest *Harmony → Auto* het sjabloon dat het best past (hier *Complementary*, good). Kies zelf een ander sjabloon of draai het met de handle aan de rand van het wiel. Met **Sector** onder *Fine-tune* stel je in hoe breed een doel is: bij *±10°* (standaard) hoeft een kleur die binnen 10° van het doel valt niet te verschuiven, bij *exact* schuift alles naar de spaak.
- **View-menu** (rechtsboven bij het wiel): hier kies je wat het wiel toont, zoals de voorspelde kleuren, de huidtoonlijn en de pixelwolk. *Explain the Wheel* legt in het kort uit wat de markers en lijnen betekenen.
- **Een kleur kiezen**: klik op een kleur en de andere kleuren vervagen iets, zijn doel verschijnt op de rand van het wiel, en onder het wiel staat zijn regelaar **Saturation** in plaats van de helderheidsbalk. Klik naast de kleuren, of druk op **Esc**, om hem weer los te laten.
- **Hue Only** (in het View-menu, of `H`): normaal staat een bleke kleur dicht bij het midden, waar je de tint nauwelijks kunt lezen. Hue Only zet alle kleuren op de rand, in banen zodat ze elkaar niet bedekken. Zo zie je dat een "witte" muur eigenlijk magenta of blauw is. Alleen de weergave verandert, niet de harmonie of de grading. Een holle stip met een ring van puntjes heeft zo weinig kleur dat zijn tint grotendeels ruis is: hij telt niet mee voor de harmonie. Een kleur zonder enige tint blijft in het midden.
- **Harmonieën vergelijken**: in het menu *Harmony* staan alle sjablonen met in woorden hoe goed ze passen, de beste bovenaan. De precieze graden staan onder *Fine-tune*. Klik er een aan om hem te kiezen. De lijst is een voorstel: kies wat past bij je intentie, ook als dat niet de bovenste is.
- **Doelen verplaatsen**: kies een kleur en er verschijnt een kleine genummerde greep op de rand van het wiel. Dat is het doel van die kleur, en je kunt hem verslepen zonder dat de andere doelen meebewegen. Bij een spaak klikt de greep vast en draait hij voortaan mee met de harmonie; zo kies je zelf welke kleur naar welke spaak gaat. Houd **⌥** ingedrukt om hem vrij te plaatsen. Dubbelklik zet het doel terug. Wil je alle doelen tegelijk zien, zet dan *Targets of All Colors* aan in het View-menu. Wil je een kleur ook levendiger of juist gedempter, gebruik dan de regelaar **Saturation** onder het wiel (−100 % tot +100 %). De driehoekjes rechts ernaast verhogen of verlagen de waarde met 1. PhotoLabs HSL Saturation van dat kanaal doet dit, dus de waarde staat in de tab **PhotoLab** en andere kleuren in hetzelfde kanaal bewegen mee; die verschijnen dan bij *Local adjustments*. Met de preview aan toont het stippellijn-bolletje wat de grading werkelijk haalt, en een dunne lijn wat er aan het doel ontbreekt. De bolletjes kunnen wel meebewegen: de wielen en HSL-handles werken op alle kleuren tegelijk.
- **Anker**: rechtsklik op een kleur ▸ *Anchor Harmony Here* draait de harmonie zo dat een spaak precies op die kleur valt, en beschermt die kleur.
- In de lijst staat per kleur wat er moet gebeuren: *Orange: hue +8° → 29°* betekent dat die kleur 8° richting het doel moet schuiven. **Groen = op doel.**
- *Skin tone*: kleuren in de huidtintband krijgen een regel erbij. Het is een vuistregel, geen huiddetectie.
- **Kleur beschermen**: sommige kleuren zijn bewust gekozen en moeten niet naar de harmonie worden getrokken, zoals de gele jas en het rode bootje. Klik op het slotje in de rij van de kleur in de lijst, of rechtsklik op de marker ▸ *Protect Color (keep its hue)*. Een beschermde kleur krijgt een oranje *Protected*-label; klik op het label om de bescherming weer op te heffen. De grading, de voorspelling en de preview tinten de foto dan rond die kleur, en de HSL-voorstellen slaan haar over. Huidtinten beschermen zichzelf (*Protect Skin Tones* in de tab Look, onder *Fine-tune*).
- **Ander kleurwiel**: *Type* in het View-menu bij het wiel (RGB, RYB, DxO, OKLCH, CIELAB, Munsell, Itten) verandert op welk wiel de harmonie wordt berekend en getekend; de kleuren zelf veranderen niet.
- **Referentiefoto**: wil je de kleuren van een andere foto als doel? Open die met **⌥⌘R** (*Compare ▸ Open Reference Photo…*). In de regel **Reference** van de tab Look zie je zijn palet; klik een staal om een kleur van jouw foto aan die referentiekleur te koppelen.
- Het DxO-kanaal en de hue-waarden zijn benaderingen op DxO's eigen kleuras. Controleer ze in PhotoLab.

## 4b. Lees de contrasten

De harmonie zegt alleen hoe de tinten op het wiel geordend zijn. Hoe een foto aanvoelt, hangt minstens zo veel af van zijn **contrasten**. In de tab Look staat de regel **Contrasts**; klik hem open: de contrasten van Johannes Itten, gemeten op alle pixels, elk als balk van 0 tot 100.

Lees het als een **karakterschets, niet als een score**. Hoog is niet beter dan laag. De vraag is of het karakter past bij je intentie.

**Werkwijze**

1. **Intentie → contrasten.** Bepaal welke één of twee contrasten de foto moeten dragen. Schrijf je in *Intention* een stemmingswoord, dan doet de app dat voor je. Bij die contrasten verschijnt een pijl (**↑** hoog of **↓** laag gewenst): groen als het al zo is, oranje halverwege, rood als het de andere kant op staat. Dichtgeklapt zegt de regel *As intended* of *Not yet as intended*.
2. **Lees het karakter.** De één of twee hoogste balken zijn waar de foto nu zijn kracht uit haalt. Vuistregel: één of twee sterke contrasten werken het best. Staat alles hoog, dan wordt de foto onrustig. Staat alles laag, dan wordt hij vlak, tenzij dat de bedoeling is, zoals bij mist.
3. **Stuur bij** met de tool die bij dat contrast hoort (tabel hieronder). Versterk wat je wilt en demp wat ermee concurreert.
4. **Controleer met de preview aan.** Elke rij toont dan *nu → voorspeld* en een streepje op de balk. Een groen getal gaat de kant van je intentie op, een rood getal de verkeerde kant. Let ook op bijwerkingen: *Warm overall* verlaagt Warm–cool en Complementary, omdat alles warm wordt.

**Per contrast**

| Contrast | Wat het zegt | Hoger | Lager |
|---|---|---|---|
| **Light–dark** | grafisch en dramatisch tegenover zacht en mistig | PhotoLab: Contrast, Tone Curve, ClearView, Selective Tone | stijl *Faded*, Blacks/Shadows omhoog |
| **Warm–cool** | spanning tussen warm licht en koele schaduw | stijl *Warm highlights, cool shadows* of *Teal & orange* | *Warm overall* / *Cool overall*, witbalans |
| **Saturation** | hoe verzadigd de kleuren zijn: gedempt of levendig | HSL Saturation omhoog, Vibrancy | HSL Saturation omlaag, stijl *Faded* |
| **Hue** | kleurrijkdom tegenover eenheid | zelden gewenst | harmonie *Analogous*, stijl *Monochrome*, HSL-hue-draaiingen naar elkaar toe |
| **Complementary** | botsende kleurparen, zoals oranje tegen blauw | harmonie *Complementary*, stijl *Teal & orange* | één van de twee families ontzadigen |
| **Extension** | een klein, sterk accent tegen een groot rustig vlak | accent beschermen (🔒) en de omgeving dempen | het accent ontzadigen |
| **Hue order** | hoe netjes de tinten het harmoniesjabloon volgen | Aim at *Harmony* | — alleen verfijnen, geen doel op zich |

**Stemmingswoorden en wat ze vragen** (Nederlands en Engels; *rustige* vindt ook *rustig*):

| Woorden | Hoog | Laag |
|---|---|---|
| rustig, kalm, sereen, stil (calm) | — | Hue, Saturation, Complementary, Light–dark |
| zacht, dromerig, pastel, luchtig, mist, nevel (soft) | — | Light–dark, Saturation |
| dramatisch, krachtig, intens, grafisch, contrast (dramatic) | Light–dark, Extension | Hue |
| somber, donker, duister, mysterieus (moody) | Light–dark | Saturation |
| energiek, levendig, vrolijk, speels, kleurrijk (energetic) | Saturation, Hue | — |
| filmisch, cinematic | Warm–cool, Complementary | — |
| nostalgisch, vintage, retro, faded | — | Saturation, Light–dark |
| fris, schoon, crisp (fresh) | — | Warm–cool |
| minimalistisch, eenvoudig, sober, monochroom | — | Hue |

Spreken twee woorden elkaar tegen, bijvoorbeeld *rustig* en *dramatisch* over Light–dark, dan laat de app dat contrast zonder pijl. Temperatuurwoorden als *warm* en *koel* sturen de stijl, niet de contrasten.

**Op de voorbeeldfoto** staan Warm–cool (93) en Complementary (78) het hoogst: het karakter is oranje zonsondergang tegen blauw water. Met de intentie *Rustige, warme avond* krijgen Hue, Saturation, Complementary en Light–dark een pijl omlaag. Light–dark (65), Hue (79) en Complementary (78) staan rood, Saturation (45) oranje: de foto is nu het tegendeel van rustig. Twee kanten op:

- **Rustig maken:** kies stijl *Warm overall* of harmonie *Analogous* en kijk met de preview of Complementary en Warm–cool dalen. Bescherm de boot en de jas, anders verdwijnt ook het accent (Extension).
- **Het karakter juist omarmen:** verander de intentie in *dramatisch*. Houd Complementary en verhoog Light–dark met een contrastcurve in PhotoLab. Vergroot Extension door het water iets te ontzadigen en de rode boot te beschermen.

**De grading laten sturen.** Wil je dat de app zelf zoekt, vink dan in de regel *Contrasts* **Steer toward your intention** aan. Dit is optioneel en staat standaard uit.

Hoe het werkt:
- De app probeert elke stijl met vier niveaus HSL Saturation en kiest de combinatie die je intentie het dichtst benadert met de kleinste ingreep.
- Het stijlmenu staat dan vast op de gekozen stijl.
- De tab toont wat er gekozen is, bijvoorbeeld *style Warm overall · HSL Saturation Blue −30, Red −30*, en de voorspelling, bijvoorbeeld *Hue 79 → 19 · Complementary 78 → 15*.
- In de PhotoLab-tab staat de HSL Saturation per kanaal. Die zet je met de hand in PhotoLab's HSL-palet, want een preset kan geen HSL bevatten.
- Beschermde kleuren (huid, het slotje) blijven buiten de verzadigingswijziging.

Voor licht–donker probeert hij ook de *Light*-palet van PhotoLab: een S-curve met donkerder Blacks en Shadows en lichter Highlights en Whites, Contrast, of het omgekeerde. Die waarden staan in de PhotoLab-tab onder **Light palette** en zet je met de hand. Op de voorbeeldfoto:
- *dramatisch* geeft een S-curve (Blacks −60, Shadows −30, Highlights +45, Whites +30): Light–dark gaat van 65 naar 100.
- *Rustige, warme avond* geeft *Warm overall*, minder verzadiging in blauw en rood, en een omgekeerde S-curve: Light–dark gaat van 65 naar 45.

De Light-palet is minder precies gekalibreerd dan Color Grading, dus controleer het resultaat in PhotoLab.

Light–dark verander je dus vooral met de Light-tools van PhotoLab, niet met Color Grading.

## 5. Naar DxO PhotoLab

Begin in de tab **Prepare**: daar zie je per regel of **White balance**, **Tone** en **Subject** in orde zijn. Kies daarna in de tab **Look** de harmonie, de stijl en met **Amount** de sterkte. Onder *Fine-tune* kies je bij *Aim at* waar de kleuren heen gaan. Naast de harmonie kan dat de referentie zijn, of **Separation**: die zet de achtergrond verder af van de tinten van het onderwerp en laat het onderwerp zelf met rust.

Haalt de grading een kleur niet, dan staat er in de lijst *Needs a local adjustment*, en onderaan de tab **PhotoLab** de regel **Local adjustments**; klik hem open. Daar lees je per kleur welk HSL-kanaal je nodig hebt en hoeveel hue er nog ontbreekt, op PhotoLabs eigen schaal, en *Show Mask* wijst aan waar de kleur zit. Maak in PhotoLab een lokale correctie op dat gebied, kies in het lokale HSL-wiel dat kanaal (niet het witte bolletje) en draai de hue. Een kleur los van de rest verschuiven kan namelijk alleen lokaal.

De tab **PhotoLab** onder het wiel toont onder **Color Grading** per toonbereik een voorgestelde **Hue** en **Sat**. Er zijn twee manieren om dat in PhotoLab te krijgen. Beide geven een startpunt, geen recept: stel altijd bij op je oog en je intentie.

**Eerst kijken wat het voorstel doet:** zet onder de foto **Preview** aan (of druk op `P`). Rechts van de verdeellijn zie je de foto met de voorgestelde waarden toegepast, links het origineel; sleep de lijn om te vergelijken. Met de drie iconen linksonder op de foto zet je de preview ook onder het origineel, of over de hele foto: daar toont de **`D`**-toets, zolang je hem ingedrukt houdt, het origineel, zoals in PhotoLab. Met *×2* of *×4* worden de tinten, de Light palette en HSL Saturation en Luminance overdreven, handig als het voorstel klein is. De hue-draaien blijven zoals voorgesteld. Sinds de kalibratie klopt de preview goed met PhotoLab (zie de README), en met de preview aan zie je op het wiel ook waar elke kleur volgens het model terechtkomt (stippellijn-bolletjes) en in de lijst een regel *Predicted …* met de huidtintband voor en na. Onder *Fine-tune* in de tab Look staat hoe ver de kleuren van hun doel zijn, nu en na de grading. Je ziet meteen of bijvoorbeeld het rode bootje oranje wordt.

![Preview met de stijl Warm highlights, cool shadows](img/stap5-preview.png)

**Een stijl erbij:** in de tab **Look** staat het menu **Style**. *Neutral* is alleen "kleuren naar hun doel". Kies *Warm highlights, cool shadows* (of andersom) en de grading geeft ook de shadows en highlights een eigen zweem, bijvoorbeeld warme lichten tegen koele schaduwen, ook als die bereiken zelf geen kleuren hebben. Er zijn er meer: *Teal & orange (cinematic)* is hetzelfde met sterkere kleuren, *Warm overall* en *Cool overall* leggen een zweem over de hele foto met het **Master**-wiel (in PhotoLab het wiel *Global* in het Color Grading-palet; de app noemt het *Master*), ten koste van de kleurfit, en *Faded (lighter shadows)* tilt de schaduwen op zonder zweem, met de schuifregelaars **Blacks** en **Shadows** van het palet **Light** (module *Selective Tone*). De tab PhotoLab toont daarvoor *Light palette, by hand*; die twee waarden zet je met de hand in (een Color Grading-preset kan ze niet dragen). Een pixel die precies zwart is blijft zwart. Staat er in je **Intention** een woord als *warm*, *warme avond* of *koel*, dan stelt de app de passende stijl zelf voor, met een knop **Use**; er verandert niets tot je klikt. Dat gaat ten koste van een stukje van de kleurfit; de regel *Grading* onder *Fine-tune* laat zien hoeveel. Kijk altijd in de preview.

### 5a. Met een preset (snel)

Stel met de schuifregelaar **Amount** in de tab Look de sterkte in (0–3, standaard 1; dubbelklik zet terug) en klik **Export Preset…**. Het `.preset`-bestand komt in PhotoLabs eigen map (`~/Library/DxO PhotoLab v10/ColorGradingPresets`) en verschijnt daar in de lijst van het **Preset**-menu van het Color Grading-palet, als *voorbeeldfoto – ColorAnalyze*.

### 5b. Handmatig, zonder preset

Wil je de preset niet gebruiken, of zelf bepalen wat je overneemt? Voer de voorstellen dan met de hand in. De namen hieronder zijn die uit PhotoLab 10 zelf (palet **Color Grading** en palet **HSL**).

**Voorbereiding**

0. Zegt de regel **White balance** in de tab **Prepare** dat er een kleurzweem is, bijvoorbeeld *Clearly warm*? Corrigeer dan eerst de witbalans in PhotoLab (de waarschuwing zegt in welke richting) en analyseer opnieuw. Wil je eerst zien wat dat met de kleuren doet, klik dan in die regel op **Pick Grey** en daarna op iets in de foto dat grijs hoort te zijn, of schuif zelf met **Temperature** en **Tint**. Alles in ColorAnalyze volgt mee: de markers, de harmonie, het voorstel en de preview. De preset kan die witbalans niet meenemen: zet haar daarom ook in PhotoLab, met het witbalanspipet op dezelfde plek (op de foto staat er een klein pipetje). De stappen van de schuifregelaars zijn geen Kelvin en geen waarden van PhotoLab. Op een bewust gekleurde scène, zoals een zonsondergang, mag je haar negeren.

1. Doe eerst de basiscorrecties in PhotoLab: **witbalans, belichting en contrast**. Een witbalansverschuiving verschuift alle kleuren, dus analyseer en grade pas daarna. (Analyseer bij voorkeur een kleine export uit PhotoLab, bijvoorbeeld 2000 px, en niet de RAW zelf.)
2. Houd het ColorAnalyze-venster open naast PhotoLab. Alles wat je in PhotoLab instelt staat in de tab **PhotoLab** onder het wiel (⌥⌘3).

**Deel 1: Color Grading, de grote lijnen (3 handelingen)**

Dit zet de algemene tint per toonbereik. Voorbeeld voor de voorbeeldfoto met de stijl *Warm highlights, cool shadows* (die de app uit de intentie *Rustige, warme avond* zelf voorstelt), zoals ColorAnalyze die kan voorstellen (de getallen hangen af van je markers, het aantal kleuren, de Amount en de stijl; die van jou kunnen dus afwijken):

| Toonbereik | Voorstel in ColorAnalyze | Wat je in PhotoLab invult |
|---|---|---|
| Shadows | Hue 227 · Sat 18 | Hue **227**, Saturation **18** |
| Midtones | geen voorstel (*already on target*) | niets, laat op 0 |
| Highlights | Hue 41 · Sat 25 | Hue **41**, Saturation **25** |

Zonder stijl (*Neutral*) zit de voorbeeldfoto al dicht bij zijn harmonie (de kleuren zijn gemiddeld 1° van hun doel), dus dan stelt de app niets voor; bij een foto die verder afwijkt zie je ook zonder stijl grotere waarden. Let ook op dat de Hue van een wiel zelden de tint van het doel is: PhotoLab telt de tint per kleurkanaal op in een breed kleurgebied, en het model kiest de Hue die de kleuren echt dichter bij hun doel brengt (zie de README).

1. Open in PhotoLab het palet **Color Grading**.
2. Kies bovenin het toonbereik: **Shadows**, **Midtones** of **Highlights** (de keuzes naast *Global*).
3. Vul onder het kleurenwiel de velden **Hue** en **Saturation** in met de getallen uit ColorAnalyze (typen in de velden kan; slepen van het stipje in het wiel kan ook, hoe verder van het midden hoe sterker de verzadiging). Laat **Luminance** op 0, tenzij de tab er een getal bij noemt (*Lum*; dat gebeurt zelden).
4. Herhaal stap 2 en 3 voor elk toonbereik dat een voorstel heeft.
5. Bereiken die de tab noemt bij *Leave … as they are* laat je ongemoeid; houd de muis erop om te zien waarom. **Master** (het eerste bolletje boven het wiel, *Global*) stelt ColorAnalyze alleen voor bij de stijlen *Warm overall* en *Cool overall*; staat er een regel *Master* in de tab, zet dan ook daar Hue en Saturation in; anders laat je het staan. **Balance** laat je ook staan, tenzij de tab er een getal voor noemt (zeldzaam) of je zelf iets wilt: naar rechts reiken de highlights verder de donkere tonen in en worden de shadows smaller, naar links andersom (gemeten in PhotoLab 10.1).
6. Is het effect te sterk? Zet in ColorAnalyze **Amount** lager (bijv. 0,5) voor lagere Sat-waarden, of verlaag de Saturation in PhotoLab zelf. Is het te zwak, zet Amount hoger (bijv. 1,7). Let op: bij 1 komen de kleuren al zo dicht bij hun targets als de grading ze kan brengen. Hoger geeft een sterkere tint, maar de kleuren komen niet dichter bij hun targets; vaak schuiven ze er juist iets vanaf (de voorspelling onder de Amount-regelaar meldt dat). De HSL-hue-draaiingen gaan nooit voorbij de target.

De Hue-getallen zijn PhotoLabs eigen tint (de HSV-tint in Rec.2020, gemeten met PhotoLab 10.1), dus je typt ze zoals ze staan. De wiel-kleur die je dan ziet is die van PhotoLab, niet de sRGB-kleur uit ColorAnalyze: puur sRGB-rood is bij PhotoLab bijvoorbeeld al tint 14.

**Deel 2: HSL, per kleur bijsturen (optioneel)**

Wil je een kleur dichter naar het doel schuiven, bijvoorbeeld omdat één kleur er na deel 1 nog uitspringt? Onderaan de tab **PhotoLab** staat **HSL, by hand**. Daar staat per HSL-kanaal hoeveel graden je de Hue moet draaien, al omgerekend naar PhotoLabs eigen ring, bijvoorbeeld *Orange Hue +4° → yellow*; houd de muis erop om te zien voor welke kleuren (de getallen hangen af van je foto en je markers). Een kanaal verschijnt alleen als het minstens 2° moet bewegen; neutrale kleuren horen daar niet in (die stuur je met deel 1). Zitten er kleuren in één kanaal die tegengestelde kanten op willen, dan staat er een oranje waarschuwing: één bolletje kan ze dan niet alle bedienen.

1. Open in PhotoLab het palet **HSL**.
2. Kies onder **Channel** (de gekleurde bolletjes) het kanaal uit de tab in ColorAnalyze (hier *Red*, *Orange* of *Blue*).
3. Zet de **Hue** van dat kanaal: in PhotoLab is dat geen getalveld maar het **bolletje op de buitenste ring** van het HSL-wiel (de positie van het kanaalbereik). Sleep het het aantal graden uit ColorAnalyze **naar de kleur die achter de pijl staat**: bij *Red Hue +29° → orange* schuif je het bolletje van rood richting oranje, zodat de rode kleuren oranjer worden. Plus is de richting rood → oranje → geel → groen → cyaan → blauw → paars → magenta (op de ring is dat tegen de klok in); min is de andere kant op. Het streepje op de ring markeert het midden van het kanaal; PhotoLab toont de graden niet, dus draai het bolletje op het oog zoveel graden vanaf dat streepje (een kwart van de ring is 90°, een twaalfde 30°). Doe het in kleine stappen en kijk naar de kleur in de foto. Wil je het kanaal precies op een kleur in de foto centreren, gebruik dan de **Hue Picker** (de pipet midden in het wiel) en klik op die kleur.
4. Gebruik **Saturation** en **Luminance** van hetzelfde kanaal alleen als je ook de verzadiging of helderheid wilt aanpassen. (**Vibrancy** werkt alleen op het hoofdkanaal en **Luminance** niet op het hoofdkanaal.)
5. Verandert het kanaal meer dan alleen jouw kleur (bijvoorbeeld de hele lucht mee)? Pas het **Color Range** van het kanaal aan: de grenzen en de uitloop op het HSL-wiel. Houd **⌘** ingedrukt tijdens het slepen om in de foto te zien welk gebied meedoet.

De graden in de tab zijn uit de sRGB-tint omgerekend naar PhotoLabs eigen kleurmeting (de tint van PhotoLab is de HSV-tint in Rec.2020, en loopt dus anders dan de sRGB-tint: puur sRGB-geel valt voor PhotoLab al bij *Green*, zie de README). Ze zijn zo goed als een bolletje op het oog kan. In de lijst staat per kleur nog de oorspronkelijke verschuiving in sRGB-graden. **Saturation**, **Luminance** en **Uniformity** van een kanaal zijn gewone getalvelden van −100 tot +100 (Uniformity 0 tot 100); die stelt ColorAnalyze niet voor. Een kleur in de lijst met *Neutral — use White Balance / Color Grading* stuur je niet met HSL maar met deel 1.

Niet elke verschuiving hoeft door te gaan. De gele jas en het rode bootje zijn bewust gekozen onderwerpkleuren: laat die gerust staan, ook al wil ColorAnalyze ze richting het harmoniedoel schuiven. Het voorstel kent je intentie niet; jij wel.

**Controleren**

1. Exporteer de bewerkte foto uit PhotoLab (zelfde uitsnede, bijvoorbeeld JPEG of TIFF).
2. Laad hem in ColorAnalyze met **Open Graded Version…** (⇧⌘O). In de lijst zie je per kleur of de afstand tot het doel kleiner (groen) of groter (rood) is geworden, en of de huidtint binnen de band is gebleven.
3. Nog niet goed? Pas in PhotoLab de getallen aan en herhaal.

## 6. Varianten vergelijken

Twijfel je tussen twee looks, bijvoorbeeld *Warm highlights, cool shadows* op Amount 1 of op 2 (of een andere stijl)? Kies de stijl en Amount en klik op de pin in de balk **Variants** onder de foto (of *Compare ▸ Pin Current as Variant*). Zo bewaar je stijl, Amount, doel en harmonie als variant met een miniatuur. Pin er zo een paar en:

- klik een miniatuur om die variant weer actief te maken (rechtsklik: *Update with Current Settings* of *Remove Variant*), of blader met **⌥⌘[** en **⌥⌘]**;
- zet de rasterschakelaar aan (*Compare ▸ Compare All Variants*) om alle varianten naast het origineel te zien; in het raster kun je inzoomen.

![Twee varianten naast het origineel](img/stap6-varianten.png)

## 7. Voor/na en bewaren

- Exporteer de bewerkte foto uit DxO (zelfde uitsnede) en laad hem met **Open Graded Version…** (⇧⌘O). Wiel en lijst tonen wat je grading met de kleuren deed, inclusief of de huidtint binnen de band bleef.
- **⌘S** bewaart de sessie naast de foto (markers, intentie, harmonie). **⇧⌘E** maakt een PNG-rapport; zo ziet het er voor de eerste analyse uit:

![PNG-rapport](img/rapport.jpg)

- Kleurenlijst als CSV (ook met `;` voor Nederlands Excel) of JSON: menu *Export* in de toolbar.
- Geen PhotoLab bij de hand? *File ▸ Export Graded Photo as TIFF… / JPEG…* schrijft de foto met het voorstel erop toegepast, volgens het gekalibreerde model (een benadering, geen PhotoLab-render).
- Staan er meer foto's in de map? **⌘[** en **⌘]** (of de pijlen in de toolbar) gaan naar de vorige en volgende; niet-bewaarde wijzigingen worden eerst als sessie opgeslagen.
- Meerdere foto's tegelijk? Open het **Series**-venster voor een gedeeld palet en een consistentiescore per foto.

Alle functies staan beschreven in de [README](../README.md).
