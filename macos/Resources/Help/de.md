# Band·je-Hilfe
Band·je nimmt Gespräche auf deinem Mac auf und macht Text daraus. Du findest es in der Menüleiste: die kleine Kassette oben rechts. Alles passiert auf deinem Mac.

## Ein Gespräch aufnehmen {#record}
Drücke ⌃⌥⌘R zum Starten und noch einmal ⌃⌥⌘R zum Stoppen.

Band·je nimmt zwei Dinge gleichzeitig auf: dein Mikrofon und allen Ton, den dein Mac abspielt. Das klappt mit jeder Telefonie-App, etwa FaceTime, Zoom, Teams, Meet oder einem Telefonat über deinen Mac. Band·je nimmt deinen Bildschirm nicht auf.

- Während der Aufnahme wird die Kassette in der Menüleiste rot, ihre Spulen drehen sich und daneben läuft die Zeit in Rot.
- Dein Mac geht nicht in den Ruhezustand, solange Band·je aufnimmt.
- macOS fragt, ob der Ton deines Mac aufgenommen werden darf, wenn du im Willkommensfenster oder unter Einstellungen › Zugriff auf **Erlauben …** klickst, sonst bei der ersten Aufnahme. Erlaube es, sonst hört Band·je nur dein Mikrofon. Zu Beginn jeder Aufnahme prüft Band·je das still und warnt dich sofort, wenn es aus ist.
- Bleibt dein Mikrofon sechs Sekunden lang stumm oder wird der Deckel geschlossen, während das eingebaute Mikrofon verwendet wird, warnt Band·je dich und bietet an, zu einem anderen Mikrofon zu wechseln.

Sag den anderen, dass du aufnimmst. In manchen Ländern und bei geschäftlicher Nutzung schreibt das Gesetz es vor, und manchmal brauchst du auch ihre Zustimmung. Du bist selbst dafür verantwortlich, das für dich geltende Recht einzuhalten. Band·je erinnert dich einmal daran, vor deiner ersten Aufnahme.

### Wo deine Aufnahmen landen
Jede Aufnahme bekommt einen eigenen Ordner in `~/Music/Bandje` (oder in dem Ordner, den du in den [weiteren Einstellungen](#settings) gewählt hast, oder in iCloud Drive › Band·je, wenn du [über iCloud synchronisierst](#settings)), benannt nach Tag und Uhrzeit, etwa `Aufnahme 6 Nov 14.32`. Dein iPhone benennt seine Aufnahmen genauso. Im Ordner liegen:

- der Ton (`.m4a`): du auf dem linken Kanal, die anderen auf dem rechten
- das Transkript (`.md`), lesbar in jeder Text- oder Markdown-App
- die Rohdaten (`.json`) mit der Zeit jedes Worts
- Zusammenfassungen als `.md`-Dateien

Öffne eine Aufnahme im [Band·je-Fenster](#player). Wähle im Menü **Aufnahmeordner öffnen**, um die Dateien zu sehen. Wird Band·je oder dein Mac während einer Aufnahme unerwartet beendet, bietet Band·je beim nächsten Start an, sie zu sichern.

## Transkripte {#transcripts}
Nach der Aufnahme schreibt Band·je auf, was gesagt wurde und wer es gesagt hat.

Das Menü zeigt den Fortschritt. Während Band·je transkribiert, kannst du schon eine neue Aufnahme starten. Ist das Transkript fertig, erscheint ein kleines grünes Häkchen auf der Kassette in der Menüleiste, und im Menü steht **Transkript fertig**: Klicke darauf, um die Aufnahme im Band·je-Fenster zu öffnen. Das Häkchen verschwindet, sobald du das Menü geöffnet hast.

- Was du sagst, ist mit **Ich** beschriftet. Was die anderen sagen, mit **Gegenseite**.
- Sprechen mehrere Personen auf der Gegenseite, unterscheidet Band·je sie: **Sprecher 1**, **Sprecher 2** und so weiter. Gib ihnen Namen mit [Sprecher benennen](#speakers).
- Dasselbe gilt für mehrere Personen an deinem Mac, etwa bei einem Meeting an einem Tisch: Statt **Ich** heißen sie dann **Sprecher 1**, **Sprecher 2** und so weiter.
- Band·je versteht 25 Sprachen, darunter Englisch, Niederländisch, Deutsch, Französisch, Spanisch, Italienisch, Portugiesisch, Polnisch, Russisch und Ukrainisch. Du musst die Sprache nicht auswählen.

Das beste Ergebnis bekommst du mit Kopfhörern. Ohne sie nimmt dein Mikrofon auch die Gegenseite aus deinen Lautsprechern auf. Band·je filtert das meiste davon heraus, aber nicht alles.

### Eine andere Datei transkribieren
Wähle **Datei transkribieren …**, um eine beliebige Audiodatei zu transkribieren, etwa eine Sprachmemo von deinem iPhone. Band·je kopiert den Ton in einen eigenen Ordner in deinem Aufnahmeordner und legt das Transkript daneben. Das Original bleibt, wo es war.

## Sprecher benennen {#speakers}
Gib den Sprechern in einem Transkript ihre echten Namen.

Öffne die Aufnahme im [Band·je-Fenster](#player) und wähle unter **Mehr** **Sprecher benennen …**, oder wähle im Menü **Sprecher benennen …**: Es öffnet die aktuelle Aufnahme. Für eine ältere Aufnahme im Menü wählst du zuerst **Letzte Aufnahmen**.

Zu jedem Sprecher siehst du sein längstes Zitat. Klicke auf die Wiedergabetaste, um diese Stelle zu hören, gib einen Namen ein und klicke auf **Sichern**. Band·je aktualisiert das Transkript und jede spätere Zusammenfassung. Lass ein Feld leer, um die Beschriftung zu behalten.

Bei einer Telefonleitung mit Sprachmenü oder Warteschleifenmusik hört Band·je manchmal mehr Sprecher, als es gab. Gib zwei Beschriftungen denselben Namen oder lass die überzählige, wie sie ist.

## Das Band·je-Fenster {#player}
Alle deine Aufnahmen in einem Fenster: anhören, mitlesen, suchen, Sprecher benennen, zusammenfassen und teilen.

Wähle im Menü **Band·je öffnen** (⌘O). Das Fenster öffnet sich auch, wenn du Band·je selbst startest, etwa über Launchpad oder Spotlight. **In Band·je öffnen** öffnet die aktuelle Aufnahme. Solange das Fenster offen ist, ist Band·je im Dock und in ⌘Tab; schließt du es, ist Band·je wieder nur in der Menüleiste. Schalte **Immer im Dock** in den [weiteren Einstellungen](#settings) ein, um das Symbol zu behalten. Beim ersten Mal öffnet sich das Fenster immer mit einer Begrüßung in zwei Schritten: zuerst die Tastenkürzel, dann mit **Weiter** die Berechtigungen, jede mit eigener Taste. Schließt du das Fenster, bleibt Band·je in der Menüleiste; beende Band·je über dieses Menü.

- Links: deine Aufnahmen nach Tag, mit Uhrzeit, Dauer und den ersten Wörtern des Transkripts. Die Suche findet Titel und Wörter in Transkripten. Unten ist **Aufnahme starten**; während der Aufnahme steht die neue Aufnahme oben mit einem roten Punkt, und nach dem Stoppen öffnet das Fenster sie.
- Rechts: die Aufnahme mit der Kassette, der Positionsleiste und der Wiedergabetaste (Leertaste). Klicke auf einen Satz, um ab dort zuzuhören; während der Wiedergabe wird der Satz hervorgehoben, den du gerade hörst, und das Transkript läuft mit. **Im Transkript suchen** (⌘F) findet Wörter.
- Neben **Transkript** ist der Tab **Zusammenfassung**. Gibt es noch keine Zusammenfassung, steht dort **Zusammenfassen**: Wähle eine Vorlage, siehe [Zusammenfassungen](#summaries). Jede Zusammenfassung bekommt einen eigenen Tab; **Weitere Zusammenfassung** erstellt eine weitere.
- Noch kein Transkript (etwa bei einer Aufnahme von deinem iPhone)? Klicke auf **Transkribieren**.
- **Teilen**: **Audio …** und **Audioseite …** teilen die Aufnahme. **Teilen als …**, **Kopieren als …** und **Sichern als …** fragen zuerst **PDF**, **Text** oder **Markdown** und sind ein Dokument: zuerst die Zusammenfassungen, dann das Transkript. Gibt es Zusammenfassungen, hakst du dort auch an, was hineinkommt (alles ist angehakt). **Sichern als …** sichert es, wo du willst, **Kopieren als …** legt es in die Zwischenablage. **Audioseite …** ist eine Datei mit Player, Transkript, Zusammenfassungen und Ton, die in jedem Browser funktioniert, auch offline. **Audioseite, kompakt (für E-Mail) …** macht den Ton kleiner. Die Seite hat einen Link zu band.je und sonst nichts.
- Auf Papier: **Drucken …** (⌘P oder unter **Teilen**) druckt dasselbe Dokument wie das PDF.
- Kopieren: **Kopieren** neben einer Zusammenfassung legt ihren Text in die Zwischenablage. Du kannst auch Text auswählen und ⌘C drücken.
- **Mehr**: **Name und Farbe …** (oder klicke auf den Titel auf der Kassette): Name und Farbe der Kassette, **Sprecher benennen …**, **Im Finder zeigen**, **Löschen …** (in den Papierkorb).
- Eine Aufnahme kannst du auch in der Liste löschen: klicke sie mit der rechten Maustaste an und wähle **Löschen …**, oder wähle sie aus und drücke ⌫. Band·je fragt vorher nach.

### Ordner
Halte Aufnahmen zusammen, für ein Projekt, einen Kunden oder ein Buch.

- **Ordner › Neuer Ordner…** (⇧⌘N): gib einen Namen und eine Farbe. Die Farbe ist auch das Tag des Ordners im Finder.
- Ordner stehen oben in der Liste. Klicke auf einen, um ihn zu öffnen; die runde Zurück-Taste oben (oder ⌘[) führt zurück. Die Aufnahme, die du gerade hörst, bleibt offen.
- Bewegen: klicke mit rechts auf eine Aufnahme oder nutze **Mehr** daneben und wähle **In Ordner bewegen**. Gibt es noch keine Ordner, erstellt **Ordner erstellen…** einen und legt die Aufnahme hinein. **Start**, oben in diesem Menü, holt sie wieder aus dem Ordner.
- Ist ein Ordner offen, nimmt die Aufnahmetaste im Fenster in diesen Ordner auf. Eine Aufnahme, die du in der Menüleiste oder mit dem Kurzbefehl startest, kommt oben in die Liste.
- Mehrere auf einmal: ⌘-Klick oder ⇧-Klick auf Aufnahmen (⌘A wählt alle), dann Rechtsklick für **In Ordner bewegen** oder **Aufnahmen löschen …**. Mehrere löschen fragt zweimal: tippe das angezeigte Wort.
- Klicke mit rechts auf einen Ordner für **Name und Farbe …**, **Exportieren…** (eine Markdown-, PDF- oder Textdatei mit allen Aufnahmen, älteste oder neueste zuerst, mit oder ohne Zusammenfassungen) und **Löschen …**. Ein Ordner mit Aufnahmen fragt zweimal: tippe das angezeigte Wort. Der Ordner und seine Aufnahmen kommen in den Papierkorb.
- Die Suche oben findet Aufnahmen in allen Ordnern; in einem Ordner sucht sie nur dort.
- Ordner werden wie Aufnahmen über iCloud synchronisiert. Aktualisiere Band·je auf deinem iPhone und iPad auch auf 1.2: ältere Versionen zeigen Aufnahmen in einem Ordner nicht.
- Lieber eine kurze Liste? Schalte **Ordner in der Liste zeigen** in den [Einstellungen](#settings) › Speicher aus und öffne Ordner über das Menü **Ordner**, auch im Menü in der Menüleiste.

## Diktat {#dictation}
Drücke ⌃⌥⌘D, sprich, und dein Text liegt in der Zwischenablage. Füge ihn mit ⌘V dort ein, wo dein Cursor steht: in einem Chat, einer E-Mail, einem Editor oder im Terminal.

Du kannst den Kurzbefehl auf zwei Arten nutzen:

- **Tippen** auf ⌃⌥⌘D: Band·je hört zu, bis du Return oder noch einmal ⌃⌥⌘D drückst. Das Return selbst geht nicht an die App.
- **Halten** von ⌃⌥⌘D: Band·je hört zu, solange du die Tasten hältst, und legt den Text in die Zwischenablage, wenn du loslässt.

Mit Esc brichst du ab. Das Symbol in der Menüleiste wird orange, solange Band·je zuhört, mit der Zeit daneben. Ein Diktat kann bis zu fünf Minuten dauern; in den letzten 30 Sekunden blinkt die Zeit. Du möchtest es hören? Schalte **Ton beim Starten und Stoppen** in [Einstellungen](#settings) › Ton ein: ein kurzer Ton, wenn Band·je zuzuhören beginnt und wenn es aufhört (nicht beim Abbrechen).

### Einfügen
Nach dem Diktieren liegt der Text in der Zwischenablage, und neben der Kassette steht kurz ⌘V. Drücke ⌘V, um ihn dort einzufügen, wo dein Cursor steht. Der Text bleibt in der Zwischenablage, bis du etwas anderes kopierst, du kannst ihn also auch später oder an mehreren Stellen einfügen.

Nichts, was du diktierst, wird gespeichert.

## Live-Transkription {#live}
Sieh groß, was gesagt wird, während es gesagt wird.

Die Live-Transkription zeigt die Worte als große Schrift auf dem Bildschirm, während jemand spricht: eine Hilfe für schwerhörige und gehörlose Menschen und für alle, die mitlesen möchten. Es passiert auf deinem Mac, wie alles in Band·je.

- Starte sie mit **Live-Transkription** im Menüleistenmenü, unter Aufnehmen, oder drücke ⌃⌥⌘L. Das Kürzel kannst du in den [Einstellungen](#settings) › Tastenkürzel ändern. Lieber eine Taste? Schalte in den Einstellungen **Taste für Live-Transkription neben Aufnahme** ein: eine kleinere Taste rechts neben der Aufnahmetaste im Fenster.
- **Nichts wird gespeichert.** Ohne Aufnahme ist der Text weg, wenn du die Ansicht mit ✕ schließt. Gespeichert wird nur eine Aufnahme, die du startest; sie bekommt nach Stopp die übliche Transkription.
- **Auch aufnehmen** (die rote Taste) startet eine Aufnahme, während der Live-Text bleibt. Beim Aufnehmen stehen Kassette und Uhr oben. **Stopp** beendet Aufnahme und Live-Text.
- Während einer Aufnahme kannst du den Text auch einblenden: Klicke auf die Sprechblase neben Stopp (oder **Live-Text zeigen** im Menü) und blende ihn mit derselben Taste wieder aus.
- **Textgröße** (aA) macht den Text kleiner oder größer.
- Es gibt keine Sprachauswahl: Band·je erkennt die Sprache selbst. Es kennt 25 Sprachen; bei jeder anderen Sprache ist der Text Unsinn.
- Die Diktiertöne in den [Einstellungen](#settings) › Ton erklingen auch beim Start und Ende des Live-Texts.
- **Kostenlos:** insgesamt 15 Minuten pro Gerät; nur die Zeit zählt, in der Band·je Ton hört (Sprache, aber auch Rauschen oder Musik), Stille nicht. Bei 5 verbleibenden Minuten sagt Band·je es, und sind sie aufgebraucht, erscheint nach der Sitzung eine Meldung. Band·je Unbegrenzt ([Band·je Unbegrenzt](#purchases)) hat kein Limit. Es braucht die Sprachmodelle, wie das Transkribieren.

## Zusammenfassungen {#summaries}
Band·je kann ein Gespräch in einer Form deiner Wahl zusammenfassen, mit Apple Intelligence auf deinem Mac.

Zusammenfassungen brauchen macOS 26 oder neuer mit eingeschaltetem Apple Intelligence. Ohne das erscheint das Menü **Zusammenfassen** nicht, und Band·je funktioniert wie gewohnt.

1. Wähle im Menü **Zusammenfassen**.
2. Wähle unter **Vorlage wählen** eine Vorlage. Band·je fasst die aktuelle Aufnahme zusammen. Für eine andere wählst du sie zuerst unter **Letzte Aufnahmen**.
3. Während Band·je arbeitet, funkeln lila Sterne in der Menüleiste. Zeig darauf, um den Fortschritt zu sehen.
4. Ist es fertig, erscheint ein kleines grünes Häkchen auf der Kassette, und das Menü zeigt **Zusammenfassung fertig**. Ist das Band·je-Fenster offen, zeigt es die Aufnahme.

Du kannst auch im [Band·je-Fenster](#player) beginnen: Wähle neben den Tabs **Zusammenfassen** und dann eine Vorlage.

Die Zusammenfassung wird neben dem Transkript als `<Name> Zusammenfassung <Vorlage>.md` gesichert. Eine Zusammenfassung dauert ein paar Sekunden bis etwa eine Minute. Lange Gespräche werden in Teilen zusammengefasst.

Die Zusammenfassung wird in der Sprache des Gesprächs geschrieben. Apple Intelligence fasst auf Englisch, Niederländisch, Deutsch, Französisch, Spanisch, Italienisch, Portugiesisch und in einigen anderen Sprachen zusammen, aber noch nicht auf Polnisch, Russisch oder Ukrainisch.

Das Modell auf deinem Mac ist klein. Es hält sich an das Gesagte, kann aber Details übersehen. Prüfe wichtige Fakten im Transkript.

Band·je bringt vier Vorlagen mit: ein Meeting, ein Vorstellungsgespräch, ein Kundeninterview und eine allgemeine Zusammenfassung. Eigene Vorlagen erstellen: siehe [Eine Vorlage erstellen](#templates).

## Eine Vorlage erstellen {#templates}
Erstelle deine eigene Vorlage für Zusammenfassungen: eine Textdatei mit den Überschriften, die du möchtest.

Eine Vorlage ist eine einfache Textdatei (`.md` oder `.txt`) in `~/Music/Bandje/Templates`. Der Dateiname wird zum Namen im Menü **Zusammenfassen**.

Am schnellsten: Ist das Band·je-Fenster geöffnet, wähle in der Menüleiste **Zusammenfassen** > **Neue Vorlage**. Band·je erstellt eine neue Vorlage mit zwei Überschriften und öffnet sie; passe sie an, sichere sie und gib ihr im Finder einen eigenen Namen.

### Mit einer Kopie beginnen
Am einfachsten kopierst du ein Beispiel und änderst es:

1. Wähle **Zusammenfassen** > **Vorlagenordner öffnen**.
2. Wähle das Beispiel aus, das deinem Wunsch am nächsten kommt, etwa `Meeting.md`.
3. Wähle im Finder Ablage > Duplizieren (⌘D) und benenne die Kopie um, zum Beispiel in `Wochenrunde.md`.
4. Öffne die Kopie in TextEdit oder einer anderen Text-App, ändere die Überschriften und sichere.

Die neue Vorlage steht sofort im Menü **Zusammenfassen**. Du kannst auch die Beispiele selbst ändern oder löschen: Band·je stellt sie nur wieder her, wenn du den ganzen Ordner Templates löschst.

### Was in eine Vorlage gehört
Eine Liste von Überschriften, jede mit einer Zeile dazu, was darunter gehört:

- `## Entscheidungen` mit der Zeile „Jede Entscheidung als Aufzählungspunkt. Nenne, wer entschieden hat.“
- `## Aufgaben` mit der Zeile „Wer, was und bis wann.“

Tipps:

- Sei konkret. „Gehaltsvorstellung mit den genauen Beträgen“ funktioniert besser als „Gehalt“.
- Bleib bei etwa fünf Überschriften. Das Modell auf deinem Mac ist klein: Weniger Überschriften ergeben bessere Antworten.
- Schreib „falls das gesagt wurde“, wenn etwas vielleicht nicht vorkommt, damit Band·je es nicht erfindet.
- Die Überschriften bleiben so, wie du sie schreibst. Der Text folgt der Sprache des Gesprächs.

## Mikrofon und Ton {#devices}
Wähle direkt im Menü, welches Mikrofon du verwendest und wohin der Ton deines Mac geht.

### Mikrofon
Das Menü **Mikrofon** listet alle Mikrofone. Das verwendete hat ein Häkchen, und sein Name steht unter dem Menüpunkt. Wählst du eines, ändert sich das Mikrofon für deinen ganzen Mac, sodass deine Telefonie-App dasselbe verwendet. Bei geschlossenem Deckel ist das eingebaute Mikrofon aus; Band·je markiert das.

### Tonausgabe
Das Menü **Tonausgabe** listet alle Geräte, die Ton abspielen können, und legt die Tonausgabe deines Mac fest. Band·je ändert sie nie von selbst.

Manche USB-Mikrofone haben eine Kopfhörerbuchse und zählen auch als Lautsprecher. Wenn deine AirPods die Verbindung trennen, schickt macOS den Ton vielleicht dorthin. Wähle dann unter Tonausgabe deine Lautsprecher.

## Einstellungen {#settings}
Tastenkürzel, der Aufnahmeordner, Berechtigungen, Öffnen bei der Anmeldung und die Sprache von Band·je.

Wähle im Menü **Einstellungen …**.

### Allgemein
Schalte **Band·je bei der Anmeldung öffnen** ein, und Band·je erscheint nach der Anmeldung von selbst in der Menüleiste. **Immer im Dock** hält Band·je im Dock, auch ohne Fenster. Du kannst das auch im Willkommensfenster wählen, wenn du Band·je zum ersten Mal öffnest. Es ist aus, bis du es einschaltest. Schaltest du es unter Systemeinstellungen > Allgemein > Anmeldeobjekte & Erweiterungen aus, zeigt Band·je das hier an. Ist **Band·je-Fenster beim Start zeigen** aus, bleibt Band·je beim Start in der Menüleiste.

Band·je folgt der Sprache von macOS. Um nur für Band·je eine andere Sprache zu verwenden, wähle sie hier und klicke auf **Band·je neu starten**. Menüs, Fenster, neue Transkripte und die Hilfe wechseln. **Wie macOS** stellt es zurück.

### Tastenkürzel
Klicke auf ein Feld und drücke die neue Kombination. Sie muss ⌘, ⌃ oder ⌥ enthalten oder eine Funktionstaste sein. Esc bricht ab, **Standardwerte** stellt ⌃⌥⌘R und ⌃⌥⌘D wieder her.

Verwendet eine andere App die Kombination schon, sagt Band·je dir das und behält die alte.

### Ton
Wähle **Mikrofon** und **Tonausgabe**, wie im Menü von Band·je. Das gilt für alle Apps, auch zum Telefonieren.

### Transkription
**Automatisch transkribieren** transkribiert jede Aufnahme, sobald du stoppst. **Sprecher erkennen** unterscheidet mehrere Stimmen (Sprecher 1, Sprecher 2…); ist es aus, bekommst du nur Ich und Gegenseite. Die Sprache erkennt Band·je selbst.

### Speicher
Schalte **Über iCloud synchronisieren** ein, und deine Aufnahmen, Transkripte, Zusammenfassungen und Vorlagen liegen in iCloud Drive › Band·je, auf deinem iPhone und deinen anderen Macs mit demselben Apple Account. Eine Aufnahme entsteht zuerst auf deinem Mac und wandert in iCloud, wenn du stoppst. Band·je fragt, ob deine vorhandenen Aufnahmen mitwandern sollen. Schaltest du es aus, ist dein eigener Ordner wieder der Aufnahmeordner; in iCloud wird nichts gelöscht, und Band·je bietet an, die Aufnahmen zurückzukopieren. Apple verschlüsselt iCloud Drive Ende-zu-Ende, wenn der erweiterte Datenschutz aktiviert ist.

Klicke auf **Ändern …** und wähle einen Ordner, irgendwo auf deinem Mac oder auf einem externen Laufwerk. Neue Aufnahmen und transkribierte Dateien landen dort. Bestehende Aufnahmen bleiben, wo sie sind, ebenso deine Vorlagen und die Sprachmodelle. **~/Music/Bandje verwenden** kehrt zum Standardordner zurück.

Liegt der Ordner in iCloud Drive, Dropbox oder einem anderen Clouddienst (auch Schreibtisch und Dokumente, wenn sie in iCloud liegen), warnt Band·je dich: Deine Aufnahmen verlassen deinen Mac dann über diesen Dienst.

### Zugriff
Ob Band·je das Mikrofon nutzen und den Ton deines Mac aufnehmen darf, mit je einer Taste (**Erlauben …** oder **Einstellungen öffnen …**). Ein grünes Häkchen heißt erlaubt; der Stand aktualisiert sich von selbst, wenn du aus den Systemeinstellungen zurückkommst. Siehe [Problemlösung](#troubleshooting).

## Band·je Unbegrenzt {#purchases}
Was kostenlos ist, was die zwei Käufe freischalten und wie du sie wiederherstellst (Band·je aus dem App Store).

Band·je ist kostenlos. Aufnehmen ist immer kostenlos und nie begrenzt.

- **Transkribieren** ist für deine ersten 5 Aufnahmen kostenlos. Eine Aufnahme zählt einmal, wenn ihre erste Transkription fertig ist; sie erneut zu transkribieren ist kostenlos.
- **Diktieren** ist für insgesamt 15 Minuten diktiertes Audio kostenlos. Ein Diktat, das läuft, wenn die Minuten aufgebraucht sind, endet ganz normal. Nach 10 Minuten sagt Band·je einmal, wie viele kostenlose Minuten noch übrig sind; das Menü in der Menüleiste zeigt es auch.
- **[Live-Transkription](#live)** ist für insgesamt 15 Minuten kostenlos. Nur die Zeit zählt, in der Band·je Ton hört, Stille nicht. Eine Sitzung, die läuft, wenn die Minuten aufgebraucht sind, läuft bis zum Ende weiter.
- Was du schon hast, bleibt deins: Transkripte, Zusammenfassungen, Teilen und Exportieren werden nie gesperrt. Zusammenfassungen sind bei jedem Transkript kostenlos.

Zwei Käufe, jeweils einmal bezahlt, kein Abo:

- **Band·je Unbegrenzt**: Transkribieren, Diktieren und Live-Transkription ohne Limit.
- **Band·je Diktieren**: Diktieren ohne Limit.

Kaufe sie unter **Einstellungen … › Käufe** oder wähle **Band·je Unbegrenzt kaufen …** im Menü Band·je, solange das Fenster offen ist. Sind die kostenlosen Transkriptionen verbraucht, zeigt **Transkribieren** zuerst Band·je Unbegrenzt; eine automatische Transkription startet dann nicht, und die Aufnahme sagt das.

Hast du Band·je gekauft, bevor es kostenlos wurde, ist alles freigeschaltet, ohne dass du etwas tun musst. Ein Kauf gilt auf jedem Mac, iPhone und iPad mit demselben Apple Account und mit der Familienfreigabe. Wähle auf einem anderen Mac **Käufe wiederherstellen**. Der kostenlose Teil zählt pro Gerät. Das Willkommensfenster sagt, was kostenlos ist, mit **Schon gekauft? Käufe wiederherstellen**.

## Datenschutz und Netzwerk {#privacy}
Deine Aufnahmen, Transkripte und Zusammenfassungen verlassen deinen Mac nie.

- Kein Konto, keine Analysen, kein Tracking. Kein Server von uns.
- iCloud nur, wenn du [Über iCloud synchronisieren](#settings) einschaltest: Dann liegen deine Aufnahmen in deinem eigenen iCloud Drive, wie deine anderen Dateien. Band·je sieht sie nie.
- Alles wird in deinem Aufnahmeordner gespeichert: `~/Music/Bandje`, außer du hast einen anderen gewählt. Löschst du einen Ordner, ist er weg. Wählst du einen Ordner in iCloud Drive oder einem anderen Clouddienst, gehen deine Aufnahmen an diesen Dienst; Band·je warnt dich vorher.
- Transkription, Sprechererkennung und Diktat laufen auf deinem Mac.
- Zusammenfassungen nutzen nur das Apple Intelligence-Modell auf deinem Mac, nie Apples Private Cloud Compute.

Die Sprach-Engine von Desert Ant Labs prüft ihre Lizenz über das Netzwerk: höchstens einmal im Monat pro Sprachmodell. Sie sendet eine zufällige Installations-ID, die Modell- und Engine-Version und die App-ID. Nie Ton, nie Text. **Über Band·je** zeigt das auch.

## Arbeitsspeicher und Speicherplatz {#resources}
Band·je ist sparsam: etwa 60 bis 70 MB Arbeitsspeicher, solange es läuft.

Die Sprachmodelle sind in Band·je enthalten: etwa 400 MB der App-Größe. Band·je lädt selbst nie etwas herunter.

Ein paar Sekunden nach dem Start lädt Band·je das Sprachmodell im Hintergrund, damit das Diktat sofort bereit ist. Beim allerersten Mal auf einem Mac dauert das etwa 20 Sekunden, weil macOS das Modell für deinen Chip optimiert. Danach geht es schnell.

Eine Stunde Ton belegt etwa 55 MB. Das Transkribieren braucht währenddessen etwas zusätzlichen Arbeitsspeicher.

## Problemlösung {#troubleshooting}
Lösungen für Dinge, die schiefgehen können.

### Prüfe zuerst die Berechtigungen
Viele Probleme kommen von einer fehlenden Berechtigung. Wähle **Einstellungen …** und sieh unter **Zugriff** nach:

- **Mikrofon**: nötig, um deine Stimme aufzunehmen und zu diktieren.
- **Ton von deinem Mac**: nötig, um die Gegenseite aufzunehmen. macOS lässt Apps diese Berechtigung nicht auslesen, deshalb prüft Band·je es selbst: Es spielt eine halbe Sekunde lang ein unhörbares Signal ab, das nie deine Lautsprecher oder AirPods erreicht, und schaut, ob es ankommt. **Erlauben …** lässt macOS fragen; nach **Einstellungen öffnen …** erscheint das Häkchen, sobald du Band·je eingeschaltet hast.

Ein grünes Häkchen heißt erlaubt. Sonst: Klicke auf **Einstellungen öffnen …**, schalte Band·je ein und komm zurück; Band·je merkt es von selbst.

Bei jedem Start prüft Band·je das Mikrofon, und den Ton deines Mac, falls der aus war, und sagt dir, wenn etwas fehlt. Willst du die Meldung nicht? Markiere **Diese Meldung nicht mehr anzeigen** oder schalte unter Zugriff **Beim Start warnen, wenn etwas fehlt** aus.

### Die Gegenseite fehlt in der Aufnahme
macOS hat Band·je nicht erlaubt, den Ton deines Mac aufzunehmen. Band·je warnt dich davor zu Beginn einer Aufnahme. Geh zu Systemeinstellungen > Datenschutz & Sicherheit > Aufnahme von Bildschirm & Systemaudio und aktiviere Band·je unter „Nur Aufnahme von Systemaudio“. Klappt es danach noch nicht sofort? Starte Band·je neu.

### Meine eigene Stimme fehlt
Sieh im Menü **Mikrofon** nach. Bei geschlossenem Deckel ist das eingebaute Mikrofon aus: Wähle ein anderes. Darf Band·je das Mikrofon gar nicht verwenden, aktiviere es unter Systemeinstellungen > Datenschutz & Sicherheit > Mikrofon.

### Ich höre nichts, seit ich meine AirPods herausgenommen habe
macOS hat den Ton an ein anderes Gerät geschickt, etwa ein USB-Mikrofon mit Kopfhörerbuchse. Wähle deine Lautsprecher unter **Tonausgabe**.

### Das Transkript ist Kauderwelsch
Das Gespräch ist wahrscheinlich in einer Sprache, die Band·je nicht kennt. Band·je kann das nicht erkennen und schreibt deshalb auf, was es zu hören glaubt.

### Es gibt mehr Sprecher, als es gab
Sprachmenüs, Warteschleifenmusik und schlechte Verbindungen können die Sprechererkennung durcheinanderbringen. Gib den Beschriftungen unter [Sprecher benennen](#speakers) die richtigen Namen.

### Zusammenfassen fehlt im Menü
Zusammenfassungen brauchen macOS 26 oder neuer mit eingeschaltetem Apple Intelligence unter Systemeinstellungen > Apple Intelligence & Siri. Die Sprache deines Mac und die Sprache von Siri müssen übereinstimmen.

### Der Kurzbefehl funktioniert nicht
Vielleicht verwendet eine andere App dieselbe Kombination. Wähle in den [weiteren Einstellungen](#settings) eine andere.

### Diagnose für den Support
Wähle **Help › Diagnose exportieren …** (oder halte ⌥ im Menü von Band·je in der Menüleiste gedrückt) und sichere die Datei, um sie an den Support zu schicken. Sie enthält nur, was in Band·je passiert ist, deine Einstellungen und Anzahlen: keine Aufnahmetitel, keine Transkripte, kein Audio. Band·je verschickt sie nie selbst.

## Über Band·je {#about}
Band·je wird von Neurendal B.V. in den Niederlanden entwickelt.

Sprach- und Sprechererkennung: Voz und Who von Desert Ant Labs, basierend auf NVIDIA Parakeet TDT 0.6B v3 und pyannote community-1 (CC BY 4.0). Zusammenfassungen: Apple Intelligence.

Wähle im Menü **Über Band·je** für die Versionen und Links.
