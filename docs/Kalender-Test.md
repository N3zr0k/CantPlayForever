# Ingame-Test: Kalender-Funktionen

Checkliste zum Abhaken im Spiel (WoW Forever). Zwei Durchgänge: **A** nur mit dem Spielkalender (Classic Calendar - Revived deaktiviert), **B** mit Classic Calendar - Revived aktiv. Bei einem Fehler bitte notieren: Durchgang, Schritt, was passiert ist, Ausgabe von `/cpfcalendar` und ggf. die Lua-Fehlermeldung (BugLab oder `/console scriptErrors 1`).

Vorbereitung: Modul **Kalender** unter Optionen > Allgemein > Module einschalten, Uhr auf **Ortszeit** stellen.

## 1. Feste an der Uhr (A und B)

- [ ] Optionen > Kalender > Feste > **Feste des Jahres einlesen**: nach ca. 10 s ist die Liste gefüllt, kein Lua-Fehler.
- [ ] Läuft gerade ein Fest (z. B. Winterhauchfest ab Mitte Dezember): mittlere und große Uhr zeigen Symbol und Deko.
- [ ] **Anzeige an der Uhr** durchschalten (nur Deko / Deko und Symbol / nur Symbol): Uhr ändert sich sofort.
- [ ] Ein Fest in der Liste abwählen: Symbol und Deko verschwinden.
- [ ] Maus über das Fest-Symbol: Name, Beginn und Ende stimmen mit dem Spielkalender überein.

## 2. Tooltip am Kalenderknopf der Minimap (A und B)

- [ ] Maus über den Kalenderknopf: unter Blizzards Zeilen stehen die Einträge von heute und das nächste Fest mit Countdown.
- [ ] Maus 30 s dort lassen: die Zeilen bleiben, werden nicht doppelt und flackern nicht.
- [ ] Maus weg und wieder drauf: Zeilen erscheinen wieder genau einmal.
- [ ] FPS mit und ohne Maus über dem Knopf vergleichen: kein spürbarer Unterschied (in 0.6.2 geändert).

## 3. Alarme im Kalender

- [ ] Einen einmaligen Alarm mit festem Datum und einen täglich wiederholenden Alarm anlegen.
- [ ] **A:** Beide erscheinen im Spielkalender (nur lokal, andere Charaktere/Gildenmitglieder sehen nichts).
- [ ] **B:** Beide erscheinen in Classic Calendar - Revived, nicht doppelt im Spielkalender.
- [ ] Wiederholender Alarm erscheint nur für die eingestellte Zahl an Tagen (**Wiederholende Alarme im Voraus anzeigen (Tage)**, Standard 60), nicht an vergangenen Tagen.
- [ ] Beim Alarm **Im Kalender anzeigen** aus: Eintrag verschwindet. **Icon im Kalender** an: Typ-Symbol erscheint.
- [ ] Alarm mit eigener Farbe: Eintrag hat diese Farbe.
- [ ] **A:** Klick auf den Alarm im Spielkalender öffnet ihn in den Alarm-Optionen.

## 4. Termine als Alarme

- [ ] Im Spielkalender einen eigenen Termin in 2 Tagen anlegen.
- [ ] **Alarme aus Kalenderterminen erzeugen**: der Termin steht in der Liste (Termin in Serverzeit, Alarm in Ortszeit).
- [ ] Auswählen, **Alarme aus Auswahl erzeugen**: Alarm ist scharf, mit eingestelltem **Vorlauf des Alarms (Minuten)**; Typ ist nicht änderbar, Herkunft wird angezeigt.
- [ ] Erneut importieren: der Termin wird nicht noch einmal angeboten.
- [ ] Termin im Kalender verschieben, neu einloggen: nach ca. 25 s kommt die Frage „… neue, geänderte oder gelöschte Termin(e) …“; **Termine auswählen** aktualisiert den Alarm.
- [ ] Termin löschen, neu einloggen: Frage kommt, der zugehörige Alarm kann gelöscht werden.
- [ ] Im Kampf einloggen bzw. kurz nach dem Login in einen Kampf gehen: die Frage kommt erst nach dem Kampf.

## 5. Ortszeit im Spielkalender (A)

- [ ] **Zeiten im Kalender in Ortszeit** an: Terminzeiten in Ortszeit, Serverzeit in Klammern im Tooltip.
- [ ] Termin ansehen und bearbeiten: hinter der Serverzeit steht die Ortszeit; gespeichert wird die richtige Serverzeit.
- [ ] Option aus: wieder reine Serverzeit.

## 6. Uhr-Tooltip mit Strg (A und B)

- [ ] Maus über die Uhr, **Strg** halten: Alarm-Details (Typ, nächstes Auslösen) und Termine der nächsten 7 Tage.
- [ ] Bei einem Gilden-/Einladungstermin: Ersteller, Teilnehmerzahl, eigene Zusage und Beschreibung stimmen.
- [ ] Importierte Alarme zeigen den Termin in Orts- und Serverzeit.

## 7. Automatischer Abgleich beim Anmelden (A und B)

- [ ] **Kalender beim Anmelden automatisch abgleichen** aus, neu einloggen: keine Frage nach Terminen, kein Einlesen; das laufende Fest wird trotzdem angezeigt.
- [ ] Wieder an, neu einloggen: Abgleich und Frage funktionieren wie in Abschnitt 4.

## 8. Diagnose

- [ ] `/cpfcalendar` zeigt Modulstatus und ob Classic Calendar erkannt wird (A: false, B: true).
