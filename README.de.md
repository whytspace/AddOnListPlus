<p align="center">
  <img src="Assets/logo.png" alt="AddOn List+" width="160">
</p>

# AddOn List+

[English](README.md) · **Deutsch**

**Addon Control Panel (ACP), neu gedacht: Halte deine Addons mit Sets auf allen Charakteren gleich – direkt in der AddOn-Liste des Spiels.**

In über zwanzig Jahren World of Warcraft ist die AddOn-Liste richtig gut geworden: Suche, Kategorien, Icons, sogar CPU-Werte. AddOn List+ ergänzt die paar Dinge, die ihr noch fehlen.

Vor allem eines: **Addons über alle Charaktere hinweg im Griff behalten.** Im Spiel hat jeder Charakter seine eigene Liste, und mit jedem neuen oder gelöschten Addon laufen diese Listen weiter auseinander. AddOn List+ arbeitet stattdessen mit Sets, und jeder Charakter lädt automatisch die Sets, die für ihn gelten.

Alles passiert direkt im Fenster des Spiels und fügt sich dort ein, als wäre es schon immer da gewesen. Keine zusätzlichen Fenster, nichts Neues zu lernen.

![Die Bedingungen eines Sets in der AddOn-Liste](docs/images/conditions.png)

## Funktionen

- **Sets** links neben der Liste. Ein Set lässt sich auf bestimmte Charaktere, Klassen, eine Fraktion, Berufe, Gilden oder nur einige ihrer Ränge, einen Stufenbereich oder einen Ort beschränken, etwa Schlachtzüge, Mythisch+ oder Tiefen. Gelten mehrere Sets, werden sie zusammengelegt.
- **Neu laden, wenn nötig:** Passen die geladenen Addons nach dem Einloggen oder einem Zonenwechsel nicht zu deinen Sets, fragt AddOn List+ nach.
- **Neue Addons** landen automatisch in deinem Default-Set.
- **Abhängigkeiten:** Aktivierst du ein Addon, kommen die Addons, die es braucht, gleich mit. Seine Module bleiben, wie du sie eingestellt hast; per Rechtsklick auf das Addon schaltest du es samt Modulen.
- **CPU-Last** für jedes geladene Addon, samt kleinem Verlauf der letzten Minute.
- **Gruppierung** nach Kategorie, nach Set oder einfach alphabetisch.

![Die AddOn-Liste nach Sets gruppiert](docs/images/by-set.png)

## So geht's

1. Öffne die AddOn-Liste über das Spielmenü oder mit `/alp`.
2. Fang mit den Addons dieses Charakters an – oder bei null.
3. Klick auf **Neues Set**, hak die gewünschten Addons an und leg per Rechtsklick fest, wo das Set gelten soll.
   Tipp: Mit Umschalt-Klick verschiebst du ein Addon ins ausgewählte Set und nimmst es aus allen anderen heraus. So lässt sich die Liste später leicht aufteilen.

## Befehle

- `/alp` öffnet die AddOn-Liste.
- `/alp sync` prüft deine Sets sofort, statt bis zum nächsten Login oder Zonenwechsel zu warten.
- `/alp why` zeigt, welche Sets für diesen Charakter gelten und warum die anderen nicht. Praktisch, wenn ein Addon nicht lädt und du nicht weißt, warum.
- `/alp on <Set>` und `/alp off <Set>` schalten ein Set ein oder aus. Ein ausgeschaltetes Set gilt nie.
- `/alp toggle <Set>` schaltet ein Set ein, wenn es aus ist, und aus, wenn es an ist.

## Sets ein- und ausschalten

Brauchst du manche Addons nur ab und zu, etwa zum Streamen? Pack sie in ein Set und schalte es per Makro:

```
/alp toggle Streaming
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
