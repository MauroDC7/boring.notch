# Mauro Notch: ideeën en plan

Stand: 31 december 2026. Kies op nummer wat je wilt. ✅ = gebouwd.

**Werk:** klein = één korte stap, middel = een paar onderdelen, groot = zorgvuldig ontwerpen en testen.
**★** = mijn aanrader.

## Claude

| # | Idee | Wat je eraan hebt | Werk |
|---|---|---|---|
| 1 ✅ | **Klik en spring** | Klik op een sessie of melding en je springt naar het project: hetzelfde venster in VS Code of Cursor, of de terminal of Claude Desktop waarin de sessie draait. | Gebouwd |
| 2 ★ | **Toestaan of weigeren** | Je ziet de volledige opdracht en antwoordt vanuit de notch. | Groot |
| 3 | **Vragen en plannen beantwoorden** | Een keuze van Claude aanklikken of een plan lezen en goedkeuren. Bouwt voort op 2. | Groot |
| 4 ✅ | **Wat doet Claude nu?** | "Bewerkt ContentView.swift" of "Zoekt naar …" onder elke bezige sessie in de open notch. | Gebouwd |
| 5 | **Verbruik en limiet** | Hoeveel van je 5-uurs- en weeklimiet op is, en wanneer die vernieuwt. Zie "Eerst uitzoeken". | Middel |
| 6 | ~~**Mac wakker houden**~~ (geschrapt) | Je Mac valt niet vanzelf in slaap zolang Claude bezig is. Dichtklappen blijft gewoon slapen. | Klein |
| 7 | **Herinnering** | Nog een seintje als Claude al vijf minuten op je wacht. | Klein |
| 8 | **Stille uren** | Geen meldingen op ingestelde tijden; het mannetje blijft wel zichtbaar. | Klein |
| 9 | **Dagoverzicht** | "Vandaag 14 opdrachten klaar, 2 uur gewerkt." Bewaart alleen tellingen. | Middel |

## Je mannetje

| # | Idee | Wat je eraan hebt | Werk |
|---|---|---|---|
| 10 ✅ | **Levend mannetje** | Slaapt als er niets gebeurt, danst bij muziek en zweet als Claude langer dan 3 minuten bezig is. Je muis volgen is bewust weggelaten: dan moet de app al je muisbewegingen bijhouden. | Gebouwd |
| 11 | **Mini-mannetjes** | Eén kleintje per hulp-agent die Claude aan het werk zet. | Middel |
| 12 ✅ | **Mannetje per project** | Vijf mannetjes (Spiky, Bolletje, Blokje, Vlammetje en Claude). Elke sessie krijgt er een, steeds hetzelfde per project; je favoriet slaapt en danst. | Gebouwd |
| 13 | **Outfits** | Kerstmuts in december, feesthoed op je verjaardag. | Klein |
| 14 | **Aaien** | Klik op hem en hij reageert, elke keer net anders. | Klein |
| 15 | **Eigen geluidjes** | Een eigen geluid voor klaar, wachten en fout. | Klein |

## Werken

| # | Idee | Wat je eraan hebt | Werk |
|---|---|---|---|
| 16 ✅ | **Focustimer** | 25 minuten werken, 5 pauze, na vier rondes 15. De minuten staan in een ringetje naast de notch. Ook als gewone timer van 5, 15, 25 of 50 minuten. | Gebouwd |
| 17 | **Snelle notitie** | Een klein kladblok in de notch, één tekstbestandje op je schijf. | Middel |
| 18 | **Teleprompter** | Tekst loopt vlak onder je camera mee bij een presentatie of video. | Middel |
| 19 | **Microfoonknop** | Je microfoon overal tegelijk dempen, met een duidelijk teken in de notch. | Middel |
| 20 | **Opdrachten-knoppen** | Je eigen macOS Opdrachten starten met één klik. | Klein |
| 21 | **Koptelefoonbatterij** | Batterij van je AirPods of koptelefoon bij het verbinden. Zie "Eerst uitzoeken". | Middel |
| 25 ✅ | **Tabbladen** | Knoppen linksboven in de open notch: muziek en Claude, focustimer, taken en Slack. | Gebouwd |
| 26 ✅ | **Takenlijst** | Taken typen en afvinken in de notch. De notch blijft open zolang je typt. | Gebouwd |
| 27 ✅ | **Slack-meldingen** | Privéberichten en vermeldingen vallen uit de notch, met foto en naam. Klik en je bent in het gesprek. Je maakt er eenmalig een eigen Slack-app voor; de stappen staan bij Instellingen > Functies. | Gebouwd |

## Muziek en uiterlijk

| # | Idee | Wat je eraan hebt | Werk |
|---|---|---|---|
| 22 | **Formaat instellen** | De open notch smaller of lager maken. | Middel |
| 23 | **Titel altijd zichtbaar** | Nummer en artiest blijven bij de dichte notch staan. | Klein |
| 24 | **Songtekst onder de notch** | De huidige regel loopt mee terwijl de notch dicht is. | Middel |

## Eerst uitzoeken

- **5, verbruik:** Claude Code geeft deze cijfers aan de statusregel van de *terminal*, en alleen bij een betaald abonnement. Of het ook lukt als je alleen in VS Code werkt, is niet bevestigd. Sommige andere apps gebruiken hiervoor je inloggegevens; dat doen we niet.
- **19 en 21:** de app draait afgeschermd (sandbox). Mogelijk zijn extra rechten nodig voor geluid en Bluetooth.

## Liever niet

| Idee | Waarom niet |
|---|---|
| Alle macOS-meldingen in de notch | Meest gevraagd bij Boring Notch, maar Apple biedt er geen officiële weg voor. Het vraagt te ruime rechten en gaat snel stuk. Slack (27) loopt daarom via Slack zelf. |
| Weer en systeemstatistieken | Moeten steeds gegevens ophalen of meten. Dat botst met "super licht". |
| Klembordgeschiedenis | Bewaart al snel ook gekopieerde wachtwoorden. |
| Stemming uit je opdrachten lezen | Een andere app doet dit door je tekst naar een AI-dienst te sturen. Kost geld en privacy. |

## Voorgesteld plan

De volgorde past zich aan je keuze aan.

1. **Ronde 1, snel merkbaar: 1, 4 en 10 (gebouwd). 6 is geschrapt.**
   Klaar als: je Mac na afloop weer gewoon slaapt, en het mannetje in rust geen meetbare CPU kost.
2. **Ronde 2, toestemming: 2.**
   Klaar als: de volledige opdracht altijd leesbaar is, een klik nooit bij de verkeerde vraag terechtkomt, en Claude gewoon zelf blijft vragen als de notch uit staat of je niet reageert.
   Daarna beslissen of 3 ook de moeite waard is.
3. **Ronde 3, werken: 16, 25, 26 en 27 (gebouwd). De timer is nog niet getest met een Mac die echt slaapt.**
   Klaar als: de timer klopt na slaapstand en stilstaat zonder verbruik als hij uit is.

### Vaste regels bij elke ronde

- Elk onderdeel kan uit in de instellingen.
- Geen voortdurend controleren op de achtergrond: de app reageert alleen op gebeurtenissen.
- Vrijwel 0% CPU in rust; de app blijft rond 15 MB.
- Niets van je gesprekken op schijf, niets naar buiten.
- Elke ronde: bouwen, testen, meten, committen. Jij probeert hem voordat de volgende begint.

## Bronnen

- Stemmen bij [Boring Notch](https://github.com/TheBoredTeam/boring.notch/issues): meldingen (#592, 13), teleprompter (#351, 8), titel altijd zichtbaar (#797, 7), formaat (#300, 5), koptelefoonbatterij (#1387, 2), songtekst (#1384, 2).
- Claude in de notch: [Vibe Island](https://github.com/vibeislandapp/vibe-island), [Notchi](https://github.com/sk-ruban/notchi), [Vibe Notch](https://github.com/farouqaldori/vibe-notch), [Atoll](https://github.com/rutmehta/Atoll). Functies volgens hun eigen beschrijving, niet zelf getest.
- Algemene notch-app: [MacNotch](https://setapp.com/apps/macnotch) (focustimer, notities, koptelefoonbatterij).
- Techniek: [hooks](https://code.claude.com/docs/en/hooks.md) en [statusregel](https://code.claude.com/docs/en/statusline.md) van Claude Code.
