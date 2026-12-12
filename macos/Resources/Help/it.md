# Aiuto di Band·je
Band·je registra le conversazioni sul tuo Mac e le trasforma in testo. Si trova nella barra dei menu: la piccola musicassetta in alto a destra. Tutto avviene sul tuo Mac.

## Registrare una conversazione {#record}
Premi ⌃⌥⌘R per iniziare e di nuovo ⌃⌥⌘R per fermare.

Band·je registra due cose insieme: il tuo microfono e tutto l’audio riprodotto dal Mac. Funziona con qualsiasi app di chiamata, come FaceTime, Zoom, Teams, Meet o una telefonata tramite il Mac. Band·je non registra lo schermo.

- Durante la registrazione la musicassetta nella barra dei menu diventa rossa, le bobine girano e accanto scorre il tempo in rosso.
- Il Mac non va in stop mentre Band·je registra.
- macOS chiede il permesso di registrare l’audio del Mac quando fai clic su **Consenti…** nel benvenuto o in Impostazioni › Accesso, altrimenti alla prima registrazione. Consentilo, altrimenti Band·je sente solo il tuo microfono. All’inizio di ogni registrazione Band·je lo controlla, in silenzio, e ti avvisa subito se è disattivato.
- Se il microfono resta muto per sei secondi, o se chiudi il coperchio mentre usi il microfono integrato, Band·je ti avvisa e propone di passare a un altro microfono.

Avvisa gli altri che stai registrando. In alcuni paesi, e per uso lavorativo, è obbligatorio per legge, e a volte serve anche il loro consenso. Sei responsabile del rispetto della legge che ti riguarda. Band·je te lo ricorda una volta, prima della prima registrazione.

### Dove finiscono le registrazioni
Ogni registrazione ha una propria cartella in `~/Music/Bandje` (o nella cartella scelta in [Impostazioni](#settings), oppure iCloud Drive › Band·je quando [sincronizzi con iCloud](#settings)), con il giorno e l’ora come nome, ad esempio `Registrazione 6 nov 14.32`. Il tuo iPhone dà lo stesso tipo di nome alle sue registrazioni. Nella cartella:

- l’audio (`.m4a`): tu sul canale sinistro, gli altri sul destro
- la trascrizione (`.md`), leggibile con qualsiasi app di testo o Markdown
- i dati grezzi (`.json`) con l’orario di ogni parola
- i riassunti, come file `.md`

Apri una registrazione nella [finestra di Band·je](#player). Scegli **Apri cartella registrazioni** nel menu per vedere i file. Se Band·je o il Mac si chiude all’improvviso durante una registrazione, Band·je propone di salvarla al successivo avvio.

## Trascrizioni {#transcripts}
Quando fermi la registrazione, Band·je scrive ciò che è stato detto e chi l’ha detto.

Il menu mostra l’avanzamento. Puoi avviare una nuova registrazione mentre Band·je trascrive. Quando la trascrizione è pronta, sulla musicassetta nella barra dei menu compare un piccolo segno di spunta verde e il menu mostra **Trascrizione pronta**: fai clic per aprire la registrazione nella finestra di Band·je. Il segno di spunta scompare dopo che hai aperto il menu.

- Ciò che dici tu è etichettato **Io**. Ciò che dicono gli altri è etichettato **Interlocutore**.
- Quando dall’altra parte parlano più persone, Band·je le distingue: **Parlante 1**, **Parlante 2** e così via. Dai loro un nome con [Nomina parlanti](#speakers).
- Lo stesso vale per più persone intorno al tuo Mac, ad esempio in una riunione allo stesso tavolo: invece di **Io** diventano **Parlante 1**, **Parlante 2** e così via.
- Band·je capisce 25 lingue, tra cui inglese, olandese, tedesco, francese, spagnolo, italiano, portoghese, polacco, russo e ucraino. Non serve scegliere la lingua.

Per il miglior risultato, usa le cuffie durante una chiamata. Senza cuffie il microfono capta anche l’interlocutore dagli altoparlanti. Band·je ne filtra la maggior parte, ma non tutto.

### Trascrivere un altro file
Scegli **Trascrivi file…** per trascrivere qualsiasi file audio, ad esempio un memo vocale dell’iPhone. Band·je copia l’audio in una propria cartella nella cartella delle registrazioni e ci mette accanto la trascrizione. L’originale resta dov’era.

## Nominare i parlanti {#speakers}
Dai ai parlanti di una trascrizione il loro vero nome.

Apri la registrazione nella [finestra di Band·je](#player) e scegli **Nomina parlanti…** in **Altro**, oppure scegli **Nomina parlanti…** nel menu: si apre la registrazione attuale. Per lavorare su una registrazione precedente dal menu, scegli prima **Registrazioni recenti**.

Per ogni parlante vedi la sua frase più lunga. Fai clic sul pulsante di riproduzione per ascoltare quel pezzo, scrivi un nome e fai clic su **Salva**. Band·je aggiorna la trascrizione ed eventuali riassunti successivi. Lascia un campo vuoto per mantenere l’etichetta.

Su una linea telefonica con un menu o una musica d’attesa, a volte Band·je sente più parlanti di quanti ce ne fossero. Dai a due etichette lo stesso nome, oppure lascia com’è quella in più.

## La finestra di Band·je {#player}
Tutte le tue registrazioni in un’unica finestra: ascolta, segui il testo, cerca, nomina i parlanti, riassumi e condividi.

Scegli **Apri Band·je** nel menu (⌘O). La finestra si apre anche quando avvii Band·je tu stesso, ad esempio da Launchpad o Spotlight. **Apri in Band·je** apre la registrazione attuale. Mentre la finestra è aperta, Band·je è nel Dock e in ⌘Tab; chiudila e Band·je torna solo nella barra dei menu. Attiva **Sempre nel Dock** in [Impostazioni](#settings) per tenere l’icona. La prima volta la finestra si apre sempre con un benvenuto in due passi: prima le scorciatoie, poi con **Avanti** i permessi, ognuno con il suo pulsante. Se chiudi la finestra, Band·je resta nella barra dei menu; esci da Band·je da quel menu.

- A sinistra: le tue registrazioni per giorno, con l’ora, la durata e le prime parole della trascrizione. La ricerca trova titoli e parole nelle trascrizioni. In basso c’è **Avvia registrazione**; durante la registrazione la nuova registrazione è in cima con un punto rosso e, quando ti fermi, la finestra la apre.
- A destra: la registrazione con la musicassetta, la barra di avanzamento e il pulsante di riproduzione (Spazio). Fai clic su una frase per ascoltare da lì; durante la riproduzione la frase che senti si illumina e la trascrizione la segue. **Cerca nella trascrizione** (⌘F) trova le parole.
- Accanto a **Trascrizione** c’è la scheda **Riassunto**. Se non c’è ancora un riassunto, contiene **Riassumi**: scegli un modello, vedi [Riassunti](#summaries). Ogni riassunto ha la sua scheda; **Un altro riassunto** ne crea un altro.
- Non c’è ancora una trascrizione (ad esempio una registrazione dal tuo iPhone)? Fai clic su **Trascrivi**.
- **Condividi**: **Audio…** e **Pagina audio…** condividono la registrazione. **Condividi come…**, **Copia come…** e **Salva come…** chiedono prima **PDF**, **Testo** o **Markdown** e sono un unico documento: prima i riassunti, poi la trascrizione. Con i riassunti spunti anche cosa includere (è tutto spuntato). **Salva come…** lo salva dove vuoi, **Copia come…** lo mette negli appunti. **Pagina audio…** è un unico file con il lettore, la trascrizione, i riassunti e l’audio, che funziona in qualsiasi browser, anche offline. **Pagina audio, compatta (per e-mail)…** rende l’audio più piccolo. La pagina ha un link a band.je e nient’altro.
- Su carta: **Stampa…** (⌘P, o in **Condividi**) stampa lo stesso documento del PDF.
- Copiare: **Copia** accanto a un riassunto mette il suo testo negli appunti. Puoi anche selezionare del testo e premere ⌘C.
- **Altro**: **Nome e colore…** (o fai clic sul titolo sulla musicassetta): il nome e il colore della musicassetta, **Nomina parlanti…**, **Mostra nel Finder**, **Elimina…** (nel Cestino).
- Puoi eliminare una registrazione anche dall’elenco: fai clic destro su di essa e scegli **Elimina…**, oppure selezionala e premi ⌫. Band·je chiede prima conferma.

### Cartelle
Tieni insieme le registrazioni, per un progetto, un cliente o un libro.

- **Cartelle › Nuova cartella…** (⇧⌘N): dai un nome e un colore. Il colore è anche il tag della cartella nel Finder.
- Le cartelle sono in cima all’elenco. Fai clic su una per aprirla; il pulsante tondo Indietro in alto (o ⌘[) torna indietro. La registrazione che stai ascoltando resta aperta.
- Spostare: fai clic destro su una registrazione, oppure usa **Altro** accanto, e scegli **Sposta in cartella**. Se non ci sono ancora cartelle, **Crea cartella…** ne crea una e ci sposta la registrazione. **Home**, in cima a quel menu, la toglie di nuovo dalla cartella.
- Con una cartella aperta, il pulsante di registrazione nella finestra registra in quella cartella. Una registrazione avviata dalla barra dei menu o con l’abbreviazione va in cima all’elenco.
- Più di una alla volta: ⌘-clic o ⇧-clic sulle registrazioni (⌘A le seleziona tutte), poi clic destro per **Sposta in cartella** o **Elimina registrazioni…**. Eliminarne diverse chiede due volte: digita la parola mostrata.
- Fai clic destro su una cartella per **Nome e colore…**, **Esporta…** (un solo file Markdown, PDF o di testo con tutte le registrazioni, prima le più vecchie o le più recenti, con o senza riassunti) ed **Elimina…**. Una cartella con registrazioni chiede due volte: digita la parola mostrata. La cartella e le sue registrazioni vanno nel Cestino.
- La ricerca in alto trova le registrazioni in tutte le cartelle; dentro una cartella cerca solo lì.
- Le cartelle si sincronizzano con iCloud come le registrazioni. Aggiorna Band·je alla 1.2 anche su iPhone e iPad: le versioni precedenti non mostrano le registrazioni che sono in una cartella.
- Preferisci un elenco corto? Disattiva **Mostra le cartelle nell’elenco** in [Impostazioni](#settings) › Archiviazione e apri le cartelle dal menu **Cartelle**, anche nel menu della barra dei menu.

## Dettatura {#dictation}
Premi ⌃⌥⌘D, parla e il tuo testo è negli Appunti. Incollalo con ⌘V dove si trova il cursore: in una chat, un’email, un editor o Terminal.

Puoi usare l’abbreviazione in due modi:

- **Premi brevemente** ⌃⌥⌘D: Band·je ascolta finché non premi Return, o di nuovo ⌃⌥⌘D. Il Return non viene inviato all’app.
- **Tieni premuto** ⌃⌥⌘D: Band·je ascolta finché tieni premuti i tasti e mette il testo negli Appunti quando li rilasci.

Premi Esc per annullare. Mentre Band·je ascolta, l’icona nella barra dei menu diventa arancione, con il tempo accanto. Una dettatura può durare fino a cinque minuti; negli ultimi 30 secondi il tempo lampeggia. Vuoi sentirlo? Attiva **Suono all’avvio e all’arresto** in [Impostazioni](#settings) › Suono: un breve suono quando Band·je inizia ad ascoltare e quando si ferma (non quando annulli).

### Incollare
Dopo la dettatura, il testo è negli Appunti e accanto alla cassetta compare per un attimo ⌘V. Premi ⌘V per incollarlo dove si trova il cursore. Il testo resta negli Appunti finché non copi qualcos’altro, quindi puoi anche incollarlo più tardi o in più punti.

Niente di ciò che detti viene salvato.

## Trascrizione dal vivo {#live}
Vedi in grande ciò che viene detto, mentre viene detto.

La trascrizione dal vivo mostra le parole sullo schermo, in grande, mentre qualcuno parla: un aiuto per le persone con problemi di udito e sorde, e per chi vuole seguire il discorso. Avviene sul tuo Mac, come tutto in Band·je.

- Avviala con **Trascrizione dal vivo** nel menu della barra dei menu, sotto Registra, oppure premi ⌃⌥⌘L. Puoi cambiare la scorciatoia in [Impostazioni](#settings) › Scorciatoie. Preferisci un pulsante? Attiva **Pulsante per la trascrizione dal vivo accanto a Registra** nelle Impostazioni: un pulsante più piccolo a destra del pulsante di registrazione nella finestra.
- **Non viene conservato nulla.** Senza registrazione, il testo sparisce quando chiudi la vista con ✕. Viene salvata solo una registrazione che avvii tu, e dopo Stop riceve la trascrizione consueta.
- **Registra anche** (il pulsante rosso) avvia una registrazione mentre il testo dal vivo resta visibile. Durante la registrazione, la cassetta e l’orologio stanno in alto. **Stop** termina la registrazione e il testo dal vivo.
- Durante una registrazione puoi anche mostrare il testo: fai clic sul fumetto accanto a Stop (o **Mostra testo dal vivo** nel menu) e nascondilo con lo stesso pulsante.
- **Dimensione del testo** (aA) rende il testo più piccolo o più grande.
- Non c’è scelta della lingua: Band·je riconosce la lingua da solo. Ne conosce 25; con qualsiasi altra lingua il testo è senza senso.
- I suoni di dettatura in [Impostazioni](#settings) › Suono si sentono anche all’inizio e alla fine del testo dal vivo.
- **Gratis:** 15 minuti in totale per dispositivo; conta solo il tempo in cui Band·je sente suono (parlato, ma anche rumore o musica), non il silenzio. Quando restano 5 minuti, Band·je lo dice; quando sono finiti, un messaggio lo comunica dopo la sessione. Band·je Illimitato ([Band·je Illimitato](#purchases)) non ha limiti. Servono i modelli vocali, come per trascrivere.

## Riassunti {#summaries}
Band·je può riassumere una conversazione nella forma che scegli, con Apple Intelligence sul tuo Mac.

I riassunti richiedono macOS 26 o successivo con Apple Intelligence attivo. Senza, il menu **Riassumi** non compare e Band·je funziona come al solito.

1. Scegli **Riassumi** nel menu.
2. In **Scegli un modello**, scegline uno. Band·je riassume la registrazione attuale. Per riassumerne un’altra, selezionala prima in **Registrazioni recenti**.
3. Mentre Band·je lavora, nella barra dei menu compaiono delle scintille viola. Passaci sopra con il puntatore per vedere l’avanzamento.
4. Al termine, sulla musicassetta compare un piccolo segno di spunta verde e il menu indica **Riassunto pronto**. Se la finestra di Band·je è aperta, mostra la registrazione.

Puoi anche partire dalla [finestra di Band·je](#player): scegli **Riassumi** accanto ai pannelli e seleziona un modello.

Il riassunto viene salvato accanto alla trascrizione come `<nome> riassunto <modello>.md`. Un riassunto richiede da pochi secondi a circa un minuto. Le conversazioni lunghe vengono riassunte a pezzi.

Il riassunto è scritto nella lingua della conversazione. Apple Intelligence riassume in inglese, olandese, tedesco, francese, spagnolo, italiano, portoghese e in poche altre lingue, ma non ancora in polacco, russo o ucraino.

Il modello sul tuo Mac è piccolo. Si attiene a ciò che è stato detto, ma può perdere dei dettagli. Verifica i fatti importanti nella trascrizione.

Band·je include quattro modelli: una riunione, un colloquio di lavoro, un’intervista a un cliente e un riassunto generico. Per crearne uno tuo, vedi [Creare un modello](#templates).

## Creare un modello {#templates}
Crea un tuo modello per i riassunti: un file di testo con le intestazioni che vuoi.

Un modello è un semplice file di testo (`.md` o `.txt`) in `~/Music/Bandje/Templates`. Il nome del file diventa il nome nel menu **Riassumi**.

Il modo più rapido: con la finestra di Band·je aperta, scegli **Riassumi** > **Nuovo modello** nella barra dei menu. Band·je crea un nuovo modello con due titoli e lo apre; modificalo, salvalo e dagli un nome nel Finder.

### Parti da una copia
Il modo più semplice è copiare un esempio e modificarlo:

1. Scegli **Riassumi** > **Apri cartella dei modelli**.
2. Seleziona l’esempio più vicino a ciò che vuoi, ad esempio `Meeting.md`.
3. Nel Finder scegli Archivio > Duplica (⌘D) e rinomina la copia, ad esempio `Weekly standup.md`.
4. Apri la copia in TextEdit o in un’altra app di testo, modifica le intestazioni e salva.

Il nuovo modello compare subito nel menu **Riassumi**. Puoi modificare anche gli esempi stessi, o eliminarli: Band·je li rimette solo se elimini l’intera cartella Templates.

### Cosa mettere in un modello
Un elenco di intestazioni, ognuna con una riga su cosa va sotto:

- `## Decisioni` con la riga "Ogni decisione in un punto elenco. Indica chi ha deciso."
- `## Azioni da fare` con la riga "Chi, cosa e quando."

Suggerimenti:

- Sii preciso. "Aspettative di stipendio con gli importi esatti" funziona meglio di "Stipendio".
- Limitati a circa cinque intestazioni. Il modello sul tuo Mac è piccolo: meno intestazioni danno risposte migliori.
- Scrivi "se è stato detto" quando qualcosa potrebbe non emergere, così Band·je non se lo inventa.
- Le intestazioni restano come le scrivi. Il testo segue la lingua della conversazione.

## Microfono e audio {#devices}
Scegli quale microfono usare e dove va l’audio del Mac, direttamente dal menu.

### Microfono
Il menu **Microfono** elenca tutti i microfoni. Quello in uso ha un segno di spunta e il suo nome appare sotto la voce di menu. Sceglierne uno cambia il microfono per tutto il Mac, così l’app di chiamata usa lo stesso. Con il coperchio chiuso il microfono integrato è spento; Band·je lo indica.

### Uscita audio
Il menu **Uscita audio** elenca tutti i dispositivi che possono riprodurre audio e imposta l’uscita audio del Mac. Band·je non la cambia mai da solo.

Alcuni microfoni USB hanno un’uscita per le cuffie e contano anche come altoparlanti. Quando gli AirPods si scollegano, macOS può mandare l’audio lì. Scegli i tuoi altoparlanti in Uscita audio per risolvere.

## Impostazioni {#settings}
Abbreviazioni, cartella delle registrazioni, autorizzazioni, apertura al login e lingua di Band·je.

Scegli **Impostazioni…** nel menu.

### Generali
Attiva **Apri Band·je al login** e Band·je compare da solo nella barra dei menu dopo il login. **Sempre nel Dock** tiene Band·je nel Dock, anche senza la finestra. Puoi sceglierlo anche nella finestra di benvenuto la prima volta che apri Band·je. È disattivato finché non lo attivi. Se lo disattivi in Impostazioni di Sistema > Generali > Elementi login ed estensioni, Band·je lo mostra qui. Disattiva **Mostra la finestra di Band·je all’avvio** e Band·je resta nella barra dei menu all’avvio.

Band·je segue la lingua di macOS. Per usare un’altra lingua solo per Band·je, sceglila qui e fai clic su **Riavvia Band·je**. Menu, finestre, nuove trascrizioni e Aiuto cambiano lingua. **Come macOS** torna indietro.

### Abbreviazioni da tastiera
Fai clic su un campo e premi la nuova combinazione. Deve contenere ⌘, ⌃ o ⌥, oppure essere un tasto funzione. Esc annulla, **Ripristina predefiniti** riporta ⌃⌥⌘R e ⌃⌥⌘D.

Se un’altra app usa già la combinazione, Band·je te lo dice e mantiene quella vecchia.

### Suono
Scegli il **Microfono** e l’**Uscita audio**, come nel menu di Band·je. Vale per tutte le app, anche per le chiamate.

### Trascrizione
**Trascrivi automaticamente** trascrive ogni registrazione appena ti fermi. **Riconosci i parlanti** distingue più voci (Parlante 1, Parlante 2…); se è disattivato, ottieni solo Io e Interlocutore. Band·je riconosce la lingua da solo.

### Archiviazione
Attiva **Sincronizza con iCloud** e le tue registrazioni, trascrizioni, riassunti e modelli saranno in iCloud Drive › Band·je, sul tuo iPhone e sugli altri Mac con lo stesso Account Apple. Una registrazione viene creata prima sul Mac e passa su iCloud quando la fermi. Band·je chiede se spostare anche le registrazioni esistenti. Se la disattivi, la tua cartella torna a essere la cartella delle registrazioni; da iCloud non viene eliminato nulla e Band·je propone di copiare indietro le registrazioni. Apple cifra iCloud Drive end-to-end se la protezione avanzata dei dati è attiva.

Fai clic su **Modifica…** e scegli una cartella, ovunque sul Mac o su un disco esterno. Le nuove registrazioni e i file trascritti vanno lì. Le registrazioni esistenti restano dove sono, così come i tuoi modelli e i modelli vocali. **Usa ~/Music/Bandje** torna alla cartella standard.

Se la cartella è in iCloud Drive, Dropbox o un altro servizio cloud (anche Scrivania e Documenti quando sono in iCloud), Band·je ti avvisa: le registrazioni lasciano allora il Mac tramite quel servizio.

### Accesso
Se Band·je può usare il microfono e registrare l’audio del tuo Mac, ciascuno con il suo pulsante (**Consenti…** o **Apri impostazioni…**). Un segno di spunta verde significa consentito; lo stato si aggiorna da solo quando torni da Impostazioni di Sistema. Vedi [Risoluzione dei problemi](#troubleshooting).

## Band·je Illimitato {#purchases}
Cosa è gratuito, cosa sbloccano i due acquisti e come ripristinarli (Band·je dall’App Store).

Band·je è gratuito. Registrare è sempre gratuito e senza limiti.

- **Trascrivere** è gratuito per le tue prime 5 registrazioni. Una registrazione conta una volta, quando la sua prima trascrizione è finita; trascriverla di nuovo è gratuito.
- **Dettare** è gratuito per 15 minuti di audio dettato in totale. Una dettatura in corso quando i minuti finiscono termina normalmente. Dopo 10 minuti Band·je ti dice una volta quanti minuti gratuiti restano; lo mostra anche il menu nella barra dei menu.
- **[La trascrizione dal vivo](#live)** è gratuita per 15 minuti in totale. Conta solo il tempo in cui Band·je sente suono, non il silenzio. Una sessione in corso quando i minuti finiscono continua fino alla fine.
- Quello che hai già resta tuo: trascrizioni, riassunti, condivisione ed esportazione non vengono mai bloccati. I riassunti sono gratuiti su ogni trascrizione.

Due acquisti, ognuno pagato una volta sola, nessun abbonamento:

- **Band·je Illimitato**: trascrizione, dettatura e trascrizione dal vivo senza limiti.
- **Band·je Dettatura**: dettatura senza limiti.

Acquistali in **Impostazioni… › Acquisti**, oppure scegli **Acquista Band·je Illimitato…** nel menu Band·je mentre la finestra è aperta. Finite le trascrizioni gratuite, **Trascrivi** mostra prima Band·je Illimitato; una trascrizione automatica non parte, e la registrazione lo dice.

Se hai acquistato Band·je prima che diventasse gratuito, è tutto sbloccato senza fare nulla. Un acquisto vale su ogni Mac, iPhone e iPad con lo stesso Account Apple, e con In famiglia. Su un altro Mac scegli **Ripristina acquisti**. La parte gratuita si conta per dispositivo. La finestra di benvenuto dice cosa è gratis, con **Già acquistato? Ripristina acquisti**.

## Privacy e rete {#privacy}
Audio, trascrizioni e riassunti non lasciano mai il tuo Mac.

- Nessun account, nessuna analisi, nessun tracciamento. Nessun server nostro.
- iCloud solo se attivi [Sincronizza con iCloud](#settings): allora le tue registrazioni sono nel tuo iCloud Drive, come gli altri tuoi file. Band·je non le vede mai.
- Tutto è salvato nella cartella delle registrazioni: `~/Music/Bandje`, a meno che tu non ne abbia scelta un’altra. Elimina una cartella e non c’è più. Se scegli una cartella in iCloud Drive o in un altro servizio cloud, le registrazioni vanno a quel servizio; Band·je ti avvisa prima.
- Trascrizione, riconoscimento dei parlanti e dettatura avvengono sul tuo Mac.
- I riassunti usano solo il modello di Apple Intelligence sul tuo Mac, mai Private Cloud Compute di Apple.

Il motore vocale di Desert Ant Labs verifica la licenza tramite la rete: al massimo una volta al mese per modello vocale. Invia un ID di installazione casuale, la versione del modello e del motore e l’ID dell’app. Mai audio, mai testo. Lo mostra anche **Informazioni su Band·je**.

## Memoria e spazio {#resources}
Band·je è leggero: circa 60-70 MB di memoria mentre è in esecuzione.

I modelli vocali sono inclusi in Band·je: circa 400 MB delle dimensioni dell’app. Band·je non scarica mai nulla da solo.

Pochi secondi dopo l’avvio, Band·je carica il modello vocale in background, così la dettatura è subito pronta. La primissima volta su un Mac ci vogliono circa 20 secondi, perché macOS ottimizza il modello per il tuo chip. Dopo è rapido.

Un’ora di audio occupa circa 55 MB. Trascriverla richiede un po’ di memoria in più durante l’elaborazione.

## Risoluzione dei problemi {#troubleshooting}
Soluzioni per ciò che può andare storto.

### Controlla prima le autorizzazioni
Molti problemi dipendono da un’autorizzazione mancante. Scegli **Impostazioni…** e guarda in **Accesso**:

- **Microfono**: serve per registrare la tua voce e per dettare.
- **Suono del Mac**: serve per registrare l’interlocutore. macOS non permette alle app di leggere questa autorizzazione, quindi Band·je lo controlla da sé: riproduce per mezzo secondo un segnale impercettibile che non raggiunge mai i tuoi altoparlanti o AirPods, e guarda se arriva. **Consenti…** fa chiedere a macOS; dopo **Apri impostazioni…** il segno di spunta compare appena hai attivato Band·je.

Un segno di spunta verde significa consentito. Altrimenti fai clic su **Apri impostazioni…**, attiva Band·je e torna; Band·je se ne accorge da solo.

A ogni avvio Band·je controlla il microfono, e il suono del Mac se era disattivato, e ti avvisa se manca qualcosa. Non vuoi l’avviso? Seleziona **Non mostrare più questo messaggio**, oppure disattiva **Avvisa all’avvio se manca qualcosa** in Accesso.

### Nella registrazione manca l’interlocutore
macOS non ha permesso a Band·je di registrare l’audio del Mac. Band·je te lo segnala all’inizio di una registrazione. Vai in Impostazioni di Sistema > Privacy e sicurezza > Registrazione schermo e audio di sistema e attiva Band·je in Solo registrazione audio di sistema. Subito dopo non funziona ancora? Riavvia Band·je.

### Manca la mia voce
Controlla il menu **Microfono**. Con il coperchio chiuso il microfono integrato è spento: scegline un altro. Se Band·je non può usare affatto il microfono, attivalo in Impostazioni di Sistema > Privacy e sicurezza > Microfono.

### Non sento nulla dopo aver tolto gli AirPods
macOS ha mandato l’audio a un altro dispositivo, ad esempio un microfono USB con uscita per le cuffie. Scegli i tuoi altoparlanti in **Uscita audio**.

### La trascrizione non ha senso
Probabilmente la conversazione è in una lingua che Band·je non conosce. Band·je non può accorgersene, quindi scrive ciò che crede di aver sentito.

### Ci sono più parlanti di quanti ce ne fossero
Menu telefonici, musica d’attesa e linee disturbate possono confondere il riconoscimento dei parlanti. Dai alle etichette i nomi giusti in [Nomina parlanti](#speakers).

### Riassumi non è nel menu
I riassunti richiedono macOS 26 o successivo con Apple Intelligence attivo in Impostazioni di Sistema > Apple Intelligence e Siri. La lingua del Mac e quella di Siri devono coincidere.

### L’abbreviazione non funziona
Un’altra app potrebbe usare la stessa combinazione. Scegline un’altra in [Impostazioni](#settings).

### Diagnostica per l’assistenza
Scegli **Help › Esporta diagnostica…** (o tieni premuto ⌥ nel menu di Band·je nella barra dei menu) e salva il file per inviarlo all’assistenza. Contiene solo ciò che è successo in Band·je, le tue impostazioni e dei conteggi: nessun titolo di registrazione, nessuna trascrizione, nessun audio. Band·je non lo invia mai da solo.

## Informazioni su Band·je {#about}
Band·je è realizzato da Neurendal B.V. nei Paesi Bassi.

Riconoscimento vocale e dei parlanti: Voz e Who di Desert Ant Labs, basati su NVIDIA Parakeet TDT 0.6B v3 e pyannote community-1 (CC BY 4.0). Riassunti: Apple Intelligence.

Scegli **Informazioni su Band·je** nel menu per le versioni e i link.
