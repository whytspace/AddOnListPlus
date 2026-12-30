<p align="center">
  <img src="Assets/logo.png" alt="AddOn List+" width="160">
</p>

# AddOn List+

[English](README.md) · **Deutsch**

**Addon Control Panel (ACP), neu gedacht: Halte deine Addons mit Sets auf allen Charakteren gleich – direkt in der AddOn-Liste des Spiels.**

In über zwanzig Jahren World of Warcraft ist die AddOn-Liste richtig gut geworden: Suche, Kategorien, Icons, sogar CPU-Werte. AddOn List+ ergänzt die paar Dinge, die ihr noch fehlen.

Vor allem eines: **Addons über alle Charaktere hinweg im Griff behalten.** Im Spiel hat jeder Charakter seine eigene Liste, und mit jedem neuen oder gelöschten Addon laufen diese Listen weiter auseinander. AddOn List+ arbeitet stattdessen mit Sets, und jeder Charakter lädt automatisch die Sets, die für ihn gelten.

Alles passiert direkt im Fenster des Spiels und fügt sich dort ein, als wäre es schon immer da gewesen. Keine zusätzlichen Fenster, nichts Neues zu lernen.

![Links die Sets, rechts die Addons, die sie für einen Charakter im Schlachtzug ergeben](docs/images/sets.png)

## Funktionen

- **Sets** links neben der Liste. Ein Set lässt sich auf bestimmte Charaktere, Klassen, eine Fraktion, Berufe, Gilden oder nur einige ihrer Ränge, einen Stufenbereich oder einen Ort beschränken, etwa Schlachtzüge, Mythisch+ oder Tiefen – oder auf alle außer den ausgewählten.
- **Hinzufügen oder entfernen:** Ein Set fügt seine Addons hinzu oder entfernt sie, etwa um im Schlachtzug auszuschalten, was du dort nicht brauchst. Sets gelten von oben nach unten; die Reihenfolge änderst du durch Ziehen.
- **Die Addons deines Charakters:** Der letzte Eintrag unter deinen Sets zeigt, was sie für den Charakter ergeben, den du gerade spielst. Fahr mit der Maus über ein Addon, um zu sehen, welche Sets das entscheiden.
- **Ausnahmen:** Schalte ein Set für den Charakter, den du gerade spielst, immer ein oder immer aus, egal was seine Bedingungen sagen.
- **Jederzeit pausieren:** Schalte „Verwalten“ für einen Charakter aus, um seine Addons zu ändern, ohne deine Sets anzufassen. Praktisch zum Testen.
- **Neu laden, wenn nötig:** Passen die geladenen Addons nach dem Einloggen oder einem Zonenwechsel nicht zu deinen Sets, fragt AddOn List+ nach. **In Liste zeigen** öffnet die AddOn-Liste nur mit den Addons, die sich ändern.
- **Neue Addons** landen automatisch in deinem Default-Set.
- **Abhängigkeiten:** Aktivierst du ein Addon, kommen die Addons, die es braucht, gleich mit. Seine Module bleiben, wie du sie eingestellt hast; ist ein Set ausgewählt, fügst du ein Addon per Rechtsklick samt Modulen hinzu oder entfernst es. Entfernen deine Sets ein Addon, das andere brauchen, werden diese bei den Addons deines Charakters markiert.
- **CPU-Last** für jedes geladene Addon, samt kleinem Verlauf der letzten Minute.
- **Gruppierung** nach Kategorie, nach Set oder einfach alphabetisch.
- **Filter** für aktivierte oder deaktivierte Addons, für die, die sich beim Neuladen ändern, oder für die im ausgewählten Set.

![Das Fenster zum Neuladen mit den Addons, die aktiviert und deaktiviert werden](docs/images/reload.png)

## So geht's

1. Öffne die AddOn-Liste über das Spielmenü oder mit `/alp`.
2. Fang mit den Addons dieses Charakters an – oder bei null.
3. Klick auf **Neues Set**, wähle, ob es Addons hinzufügt oder entfernt, hak sie an und füg per Rechtsklick Bedingungen hinzu, wann das Set gelten soll.
   Tipp: Per Rechtsklick auf ein Addon wählst du alle seine Sets auf einmal aus, mit Umschalt-Klick verschiebst du es ins ausgewählte Set und nimmst es aus den anderen heraus. So lässt sich die Liste später leicht aufteilen.

![Art und Bedingungen eines Sets in seinem Rechtsklick-Menü](docs/images/conditions.png)

## Befehle

- `/alp` öffnet die AddOn-Liste.
- `/alp sync` prüft deine Sets sofort, statt bis zum nächsten Login oder Zonenwechsel zu warten.
- `/alp why` zeigt, welche Sets für diesen Charakter gelten und warum die anderen nicht. Praktisch, wenn ein Addon nicht lädt und du nicht weißt, warum.
- `/alp all on <Set>` und `/alp all off <Set>` schalten ein Set für alle Charaktere.
- `/alp char on <Set>` und `/alp char off <Set>` schalten ein Set für den Charakter, den du gerade spielst, immer ein oder immer aus. Mit `/alp char reset <Set>` gilt wieder die Einstellung für alle Charaktere.
- Gibst du mehrere Schritte an, etwa `/alp char on,reset <Set>`, kommt jedes Mal der nächste an die Reihe.

## Sets ein- und ausschalten

Brauchst du manche Addons nur ab und zu, etwa zum Streamen? Pack sie in ein Set, schalte es für alle Charaktere aus und mach eine Ausnahme für den Charakter, den du gerade spielst.

Oder nimm ein Makro, das die Ausnahme ein- und ausschaltet:

```
/alp char on,reset Streaming
/reload
```

## Für Addon-Autoren

Sets lassen sich über die API in [`UI/API.lua`](UI/API.lua) lesen und ändern.

## Installation

- **CurseForge:** [AddOn List+](https://www.curseforge.com/wow/addons/addon-list-plus) über die CurseForge-App installieren.
- **Manuell:** den Ordner `AddOnListPlus` nach `World of Warcraft/_retail_/Interface/AddOns` kopieren (`_forever_` für WoW Forever, `_classic_era_`, `_anniversary_` oder `_classic_` für Classic).

## Dank und Inspiration

Jahrelang habe ich meine Addons im Spiel mit [Addon Control Panel](https://www.curseforge.com/wow/addons/acp) verwaltet, und genau das hat AddOn List+ inspiriert. Nach etlichen Wechseln bei den Betreuern war es Zeit für einen Neuanfang, der auf der AddOn-Liste des Spiels aufbaut. AddOn List+ ist von Grund auf neu geschrieben und übernimmt keinen Code aus ACP.

## Feedback

Fehler gefunden oder eine Idee für eine neue Funktion? Schreib's uns auf [GitHub](https://github.com/whytspace/AddOnListPlus/issues).

## Lizenz

Veröffentlicht unter der [GNU GPLv3](LICENSE). Forks müssen quelloffen bleiben und „AddOn List+ by whytspace“ nennen.
