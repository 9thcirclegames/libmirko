# GP32: tempo, input e audio PCM

## Contesto

Il video ha già una prova. La demo `~/dev/hello-gp32` si compila con libmirko in `gp32-devbox:local`, avvia un FXE nell’emulatore e risponde alle quattro direzioni; ora servono transizioni dei tasti, tempo in millisecondi e un percorso audio collegabile.
Il difetto audio è riprodotto: un programma che chiama `gp_startSoundmixer(0)` non si collega perché mancano `gp_initSound`, `gp_addRingsegment` e `gp_clearRingbuffer`.

## Approccio

Riutilizzare il codice esistente. Campionare `gp_getButton` (`source/lowlevel/common/gp_buttons.c:34`), ricavare le transizioni dallo stato del chiamante e usare l’IRQ RTC già installato (`source/lowlevel/common/gp_timer.c:33–74`), senza aggiungere un timer PWM che possa interferire con il mixer. Ripristinare il driver `init1330.c` già usato da `mixermod.c:91–110`, senza replicare il mixer del GPSDK.

## Modifiche

- **`include/cpp_prototypes.h`, `source/lowlevel/common/gp_buttons.c`**: aggiungere `GPButtonState` (`held`, `pressed`, `released`) e `gp_pollButtons(GPButtonState *state)`. Stato iniziale a zero; una lettura GPIO per chiamata. Un tasto già tenuto al primo campionamento risulta premuto; niente ripetizione automatica, debounce o coda degli eventi tra campioni. `gp_getButton` resta invariata.
- **`include/cpp_prototypes.h`, `source/lowlevel/common/gp_timer.c`**: aggiungere `gp_getTicksMs(void)`, zero prima di `gp_initRTC`, incremento dall’inizializzazione e riavvolgimento a 32 bit. Accumulare 15,625 ms per IRQ con resto intero, separatamente dal contatore grezzo: `gp_clearRTC` continua ad azzerare solo quest’ultimo. La cadenza nominale deriva da `TICINT=0x81` e dal [manuale Samsung S3C2400, §17, p. 17-3](https://www.alldatasheetcn.com/html-pdf/109849/SAMSUNG/S3C2400/109794/366/S3C2400.html), non da una misura sulla console.
- **`Makefile:50–57`, `source/lowlevel/sound/init1330.c:166–222,274–315`, `source/lowlevel/sound/mixermod.c:79–111`, `include/cpp_prototypes.h`**: includere `init1330.o`. Riutilizzare l’arresto IIS/DMA2 per fermare davvero l’uscita, anche da `gp_stopSoundmixer`, e permettere un successivo riavvio del mixer. Esporre `gp_stopSound(void)` per chi usa direttamente `gp_initSound` e `gp_getSoundRate(void)` per leggere la frequenza configurata in Hz, calcolata dallo stesso PCLK e divisore scritti da `InitIIS` (zero a uscita ferma). Conservare firme e formati esistenti; niente resampling, MIDI o mixer nuovo.
- **`tests/gp32-smoke.sh`, `tests/gp32-smoke/`**: aggiungere una prova GP32 riproducibile, riusando il flusso ELF/FXE della demo ma senza modificare il suo repository. Tenere il caso video/input e quello PCM separati, così un guasto audio non nasconde il risultato degli altri controlli.

## Rischi

- La misura segue gli IRQ effettivamente serviti; non è un orologio civile e può perdere tempo se gli IRQ restano mascherati. Documentare la risoluzione e l’uso della sottrazione unsigned per gli intervalli.
- Per l’audio impostare il clock prima di avviare e fermare/reinizializzare prima di cambiarlo. Limitare le attese del test; se il ring buffer o il codec non funzionano, distinguere problema riprodotto, limite dell’emulatore e prova su hardware ancora necessaria. I programmi di prova non usano GPSDK o SMFS; non distribuire gli archivi temporanei.

## Verifica

1. Dalla radice: `bash tests/gp32-smoke.sh`. Lo script usa `gp32-devbox:local`, monta il checkout in sola lettura e ricompila in una copia temporanea. Deve collegare codice che richiama il mixer e controllare che l’ELF risolva i tre simboli prima mancanti.
2. Nel test headless, inviare con `--input-script` una pressione, una tenuta e un rilascio; verificare stato e azione singola. Verificare che l’uptime avanzi, che `gp_clearRTC` non lo azzeri e che 64 tick corrispondano a 1.000 ms. Se l’emulatore non consegna gli IRQ RTC, provare la conversione con tick sintetici e lasciare esplicitamente aperta la verifica di integrazione RTC sulla console.
3. Eseguire il caso PCM con `--dump-wav`: campione non silenzioso, arresto, riavvio e coerenza del rate dichiarato con il divisore. Su GP32 con revisione e firmware annotati, confermare tempo a confronto con un riferimento esterno, tasti, suono e silenzio dopo lo stop. Senza questa prova, dichiarare verificati solo build, link e i comportamenti osservati nell’emulatore.
