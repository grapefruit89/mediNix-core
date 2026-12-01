# NUGGETS — was aus den Chats geborgen wurde

> **Generiert** aus `blocks/*.json` (2026-12-01). Nicht von Hand ändern.

## 28-kernel-haertung — Kernel-Härtung: Modul-Sperre, Boot-Parameter, Blacklist, Allocator
*7 Nuggets, 3 offene Fragen*

- **D** `D-28-01` (proposed) — Die Kernel-Modullandschaft wird nach abgeschlossener Initialisierung eingefroren: security.lockKernelModules = true.
- **D** `D-28-02` (proposed) — boot.kernelParams erhält die vier Härtungsparameter slab_nomerge, init_on_alloc=1, randomize_kstack_offset=on und vsyscall=none.
- **D** `D-28-03` (proposed) — boot.blacklistedKernelModules blockt mindestens Firewire/IEEE1394, Thunderbolt, InfiniBand, NFC, CAN-Bus sowie I2C- und SPI-Slave-Treiber.
- **D** `D-28-04` (proposed) — Der systemweite Speicher-Allocator wird auf einen gehärteten Provider gestellt (Vorschlag: environment.memoryAllocator.provider = "graphene-hardened").
- **R** — *verworfen:* Die Prozesssichtbarkeit über security.hideProcessInformation = true lösen, weil das der 'moderne, saubere Weg' ohne manuellen /proc-Mount se…
- **R** — *verworfen:* pcscd abschalten (systemd.services.pcscd.enable = lib.mkDefault false), um einen doppelten /proc-Mount zu vermeiden.
- **C** — korrigiert: Der Ersatz existiert nicht mehr auffindbar. Wenn hidepid=2 gewollt ist, braucht es wieder einen expliziten Weg (Mount-Option oder systemd-Unit) — die Entscheidu…
- **Q** `Q-28-01` — Wie wird hidepid=2 in der heutigen NixOS-Version umgesetzt, nachdem security.hideProcessInformation aus der Optionssuche verschwunden ist?
- **Q** `Q-28-02` — Ist vsyscall=none auf dem Zielkernel (6.18) noch wirksam, oder hat der Kernel den Schalter inzwischen anders benannt?
- **Q** `Q-28-03` — Bringt environment.memoryAllocator.provider = "graphene-hardened" auf q958 messbaren Nutzen, oder kostet er nur Leistung (Jellyfin-Transcoding, Nix-Builds)?

## 30-systemd-syscallfilter — SystemCallFilter: die empfohlene Erweiterung um ~@mount ist wirkungslos
*4 Nuggets, 1 offene Fragen*

- **D** `D-30-01` (decided) — Der bestehende Filter bleibt bei SystemCallFilter = [ "@system-service" ]; die im Chat empfohlene Erweiterung um ~@mount, ~@swap und ~@cpu-emulation wird nicht übernommen.
- **R** — *verworfen:* SystemCallFilter zusätzlich um ~@privileged verschärfen, weil @privileged gefährlich sei.
- **R** — *verworfen:* Die Härtung der Dienste über systemd-analyze security als Fortschrittsmaß nehmen.
- **C** — korrigiert: Die Ergänzung ist wirkungslos: null Überschneidung. Wer wirklich verschärfen will, muss @system-service durch eine eigene, kleinere Allowlist ersetzen (Aufrufe …
- **Q** `Q-30-01` — Welche der 62 Aufrufe aus @system-service braucht ein typischer mediNix-Dienst tatsächlich — lohnt eine eigene, kürzere Allowlist je Rolle?

## 31-unix-socket-richtlinie — Unix Sockets First — als Richtlinie mit einer belegten Ausnahme
*4 Nuggets, 2 offene Fragen*

- **D** `D-31-01` (proposed) — Für jede Dienstschnittstelle gilt: Unix-Socket, wenn der Dienst ihn unterstützt; Loopback-TCP nur mit ausdrücklicher Begründung im Modul.
- **R** — *verworfen:* Die *arr-Apps (Sonarr, Radarr, Lidarr, Prowlarr, Readarr) ebenfalls auf Unix-Sockets migrieren, um die Richtlinie ohne Ausnahme durchzuziehe…
- **R** — *verworfen:* Die Socket-Migration über eine Regel in einer Agenten-Konfiguration (GEMINI.md) erzwingen, damit der Agent nicht eigenmächtig wieder TCP ein…
- **C** — korrigiert: Der Parallel-Chat `NixHome` behauptet an seiner msg 164 das Gegenteil: 'Alle *arr Apps unterstützen das Lauschen auf einem Unix Socket'. Die Frage ist damit off…
- **Q** `Q-31-01` — Unterstützt mindestens eine *arr-Version inzwischen einen Unix-Socket, sodass die Ausnahme schrumpft?
- **Q** `Q-31-02` — Welche Dienste in mediNix könnten heute einen Socket statt eines Ports nutzen — und wie viele Ports im Loopback-Bereich würden dadurch frei?

## 32-outbound-filter — UID-basierter Ausgeh-Filter: im Vorgänger vorhanden, in mediNix nicht
*2 Nuggets, 2 offene Fragen*

- **D** `D-32-01` (proposed) — Ein allgemeiner Ausgeh-Filter wird vorerst NICHT eingeführt; zuerst wird der tatsächliche Ausgeh-Verkehr je Dienst gemessen.
- **R** — *verworfen:* Den Filter aus dem Vorgängerrepo übernehmen, weil er dort funktioniert hat.
- **Q** `Q-32-01` — Welcher Dienst spricht heute mit welchem Ziel — und wie viele Ziele sind es insgesamt?
- **Q** `Q-32-02` — Ist ein Ausgeh-Filter für dieses Bedrohungsmodell überhaupt sinnvoll, oder schützt er nur gegen einen Angreifer, der bereits Code als Dienst-UID ausführt?

## 33-nix-werkzeugkette — Nix-Werkzeugkette: nixos-init als Langzeit-Option, CVE-Mitigation obsolet
*3 Nuggets, 1 offene Fragen*

- **D** `D-33-01` (decided) — nixos-init wird als Langzeit-Option notiert, nicht umgesetzt. Keine Änderung an der Init-Kette.
- **D** `D-33-02` (rejected) — Eine Binary-Only-Policy (nix.settings.max-jobs = 0) wird NICHT eingeführt.
- **R** — *verworfen:* Die Aussage aus dem Chat übernehmen, NixOS 25.11 bringe ein Rust-Initialisierungssystem als Systembestandteil.
- **Q** `Q-33-01` — Wo gehört eine Langzeit-Option in diesem Repo hin, nachdem todo/tasks.json abgeschafft ist?

## 34-fremde-flake-bausteine — flake-parts, hercules-ci, den, dendrix, dendritic — abgelehnt, aber nirgends verboten
*4 Nuggets, 1 offene Fragen*

- **D** `D-34-01` (decided) — flake-parts, hercules-ci-Bausteine, den, dendrix und dendritic werden nicht als Abhängigkeiten verwendet.
- **R** — *verworfen:* flake-parts als Strukturhilfe übernehmen, weil es die Flake-Definition aufteilt.
- **R** — *verworfen:* Flakes selbst als Anti-Pattern behandeln und aus dem Repo heraushalten.
- **C** — korrigiert: Flakes sind im Einsatz. Ausgeschlossen sind einzelne Bausteine darum herum (flake-parts, dendritic-Werkzeuge). Das ist eine Entscheidung über Abhängigkeiten, ni…
- **Q** `Q-34-01` — Gehören abgelehnte Fremdwerkzeuge überhaupt in eine Technologie-Verbotsliste, oder braucht es eine zweite Liste 'abgelehnte Abhängigkeiten'?

## 35-login-haertung-ohne-passwort — Login-Härtung ohne Passwörter: nur Core-Dumps bleiben relevant
*4 Nuggets, 2 offene Fragen*

- **D** `D-35-01` (proposed) — Core-Dumps werden systemweit abgeschaltet (PAM-Limit core=0 für login und sshd, kein Coredump-Schreiben).
- **D** `D-35-02` (decided) — MaxAuthTries, LoginGraceTime, failDelay und PAM-Limits werden NICHT übernommen.
- **R** — *verworfen:* nix-mineral als Modul importieren, um die Härtung in einem Schritt zu bekommen.
- **R** — *verworfen:* kernel.unprivileged_userns_clone = 0 setzen, um User-Namespaces zu verbieten.
- **Q** `Q-35-01` — Ist Passwort-Anmeldung auf q958 tatsächlich aus, obwohl mediNix PasswordAuthentication nicht setzt?
- **Q** `Q-35-02` — Schreibt systemd-coredump heute Cores auf die Platte — und landen sie im persistenten Journal?

## 36-arbeitskarte-und-vorfilter — Erst die Karte, dann der Vorfilter: wie man 14.000 Zeilen Chatverlauf auswertet
*3 Nuggets, 1 offene Fragen*

- **D** `D-36-01` (decided) — Jedes Projekt hat eine Arbeitskarte, die der Agent zu Beginn liest — hier map.md im Root und je Domäne.
- **D** `D-36-02` (decided) — Große Chat-Exporte werden vorgefiltert (mechanisch) und nur der Rest einer KI vorgelegt — nicht Zeile für Zeile geprüft.
- **R** — *verworfen:* Die 14.000-Zeilen-Datei Zeile für Zeile von einer KI prüfen lassen und nur die nicht erledigten Zeilen umsetzen.
- **Q** `Q-36-01` — Welche Marker taugen als Vorfilter wirklich — und welche sind so häufig, dass sie nichts filtern?

## 37-abbruch-politik-und-secureboot — Wann das System die Arbeit verweigert: Secure Boot und die Abbruch-Politik
*4 Nuggets, 1 offene Fragen*

- **D** `D-37-01` (decided) — Secure Boot (und damit lanzaboote) wird nicht implementiert.
- **D** `D-37-02` (proposed) — Heute bricht ein Verstoß gegen die Verbotsliste den Build ab. Der Chat hielt das Gegenteil fest — ob die Umkehr bewusst war, ist nicht belegt.
- **R** — *verworfen:* Verbotsverstöße nur als Warnung im Build-Log ausgeben, damit ein Build nie abbricht.
- **C** — korrigiert: Der Chat endet bei Warnungen; heute bricht das Gate den Build ab. Der Unterschied ist belegt, die Absicht dahinter nicht — deshalb als offene Frage, nicht als b…
- **Q** `Q-37-01` — Soll es zwei Stufen geben — harte Verbote (Abbruch) und Empfehlungen (Warnung) — und wo verläuft die Grenze?

## 38-store-gc-fehlt — Der Nix-Store wächst unbegrenzt: keine automatische Garbage Collection
*2 Nuggets, 1 offene Fragen*

- **D** `D-38-01` (proposed) — Automatische Store-GC wird eingerichtet: nix.gc.automatic = true mit einer expliziten Retention, plus nix.optimise.automatic.
- **R** — *verworfen:* Generationen unbegrenzt behalten, weil jede Generation ein Rückweg ist.
- **Q** `Q-38-01` — Welche Retention passt zu diesem Host — 30 Tage, 10 Generationen oder beides?

## 39-notfallzugang-initrd — SSH vor dem Boot: NixOS kann es, aber nicht mit Dropbear
*8 Nuggets, 2 offene Fragen*

- **D** `D-39-01` (decided) — Der Notfallzugang wird über die eingebaute Option gebaut (boot.initrd.network.enable + boot.initrd.network.ssh.enable mit authorizedKeys), nicht über einen eigenen Dropbear.
- **D** `D-39-02` (rejected) — Ein eigener Dropbear im initrd wird nicht gebaut.
- **D** `D-39-03` (decided) — Der initrd-SSH-Zugang wird im Break-glass-Abschnitt von 52-security/README.md dokumentiert — mit dem Hinweis, dass er im LAN offen und nur per Key erreichbar ist.
- **D** `D-39-04` (decided) — Ein Wechsel auf einen kleineren SSH-Server (Dropbear, TinySSH) bringt für diesen Zweck keinen Gewinn und wird nicht verfolgt.
- **R** — *verworfen:* Den initrd-SSH als dauerhaft laufenden Dienst einrichten, damit man jederzeit hineinkommt.
- **R** — *verworfen:* Auf einen systemd-eigenen SSH-Server umsteigen, weil systemd 'leichter' sei als OpenSSH.
- **C** — korrigiert: Die eingebaute NixOS-Variante ist selbstbegrenzend: sie stirbt mit dem Ende von stage-1. Das Argument trifft nur einen selbstgebauten Dauerläufer.
- **C** — korrigiert: NixOS nutzt dafür OpenSSH (boot.initrd.network.ssh, Konfiguration von services.openssh geerbt). Dropbear wäre eine Eigenbaulösung ohne Mehrwert auf diesem Host.
- **Q** `Q-39-01` — Hat q958 einen physischen Notfallweg (Monitor/Tastatur, seriell, KVM) — oder ist der initrd-SSH die einzige Option?
- **Q** `Q-39-02` — Welche Netzwerkkarte braucht boot.initrd.availableKernelModules, und klappt DHCP im initrd auf dieser Hardware?

## 40-zfs-abgelehnt — ZFS ist abgelehnt — steht aber in keiner Verbotsliste
*2 Nuggets, 0 offene Fragen*

- **D** `D-40-01` (proposed) — ZFS wird nicht verwendet; die Ablehnung wird in der Verbotsliste festgehalten.
- **R** — *verworfen:* hostId bzw. ZFS-Kennungen in die Host-Konfiguration aufnehmen, weil ein Audit sie als fehlend gemeldet hat.

## 41-policy-mode-warn-strict — Der Nutzer hat einen Warn-/Strict-Schalter gebaut — heute fehlt er
*3 Nuggets, 1 offene Fragen*

- **D** `D-41-01` (proposed) — Ein zweistufiger Prüfmodus (warn | strict) als Option ist zu prüfen; heute gilt ausnahmslos fail-closed.
- **R** — *verworfen:* Alle Assertions ersatzlos auf Warnungen umstellen, damit nichts mehr blockiert.
- **C** — korrigiert: Sie sind dokumentiert (README §7), aber zwei Chats zeigen den entgegengesetzten Wunsch des Nutzers. Der Widerspruch ist ungelöst, nicht entschieden.
- **Q** `Q-41-01` — Wo genau verläuft die Grenze zwischen 'beim Bauen warnen' und 'beim Deployen abbrechen' — und wie wird der Modus umgeschaltet (Option, Umgebungsvariable, Host-P…

## 42-modul-whitelist-und-lockdown — Modul-Whitelist per modprobe-Regel und Kernel-Lockdown — beides fehlt
*3 Nuggets, 2 offene Fragen*

- **D** `D-42-01` (proposed) — Modul-Laden wird als Whitelist gedacht: eine modprobe-Regel, die standardmäßig blockt, plus eine explizite Liste der benötigten Module.
- **D** `D-42-02` (proposed) — Kernel-Lockdown wird geprüft (lockdown=integrity), aber nur mit vorherigem Test — er kann Treiber und Debug-Schnittstellen abschneiden.
- **R** — *verworfen:* Sich auf die Modul-Blacklist verlassen und die Whitelist für später aufheben.
- **Q** `Q-42-01` — Welche Module braucht q958 tatsächlich beim Boot — und wie erzeugt man die Liste reproduzierbar aus dem Ist-Zustand statt aus dem Gedächtnis?
- **Q** `Q-42-02` — Verträgt sich lockdown=integrity mit Nix-Builds und dem Laden eigener Kernelmodule?

## 43-siem-schichtung — SIEM: drei Schichten, drei Orte — nur eine gehört ins Flake
*4 Nuggets, 3 offene Fragen*

- **D** `D-43-01` (proposed) — Die lokale Erfassungs- und Erkennungsschicht auf einem mediNix-Host ist Flake-Thema (58-observability). Zentrale Sammlung und Auswertung sind es nicht.
- **D** `D-43-02` (decided) — Die zentrale Schicht bleibt auf Unraid (VictoriaLogs + vmalert); der überwachte Host sendet nur ausgehend.
- **R** — *verworfen:* Das komplette SIEM (Wazuh/Elastic/Graylog) deklarativ in das mediNix-Flake aufnehmen.
- **R** — *verworfen:* Drei parallele Log-Agenten (journald-Forward, Vector, ein zweiter SIEM-Agent) gleichzeitig betreiben.
- **Q** `Q-43-01` — Welche Hosts sollen überhaupt berichten — nur der Realtox-VPS, ganz q958, oder die gesamte Infrastruktur?
- **Q** `Q-43-02` — Wie kommt ein ausgehender Strom in die zentrale Instanz, die heute nur auf 127.0.0.1:9428 lauscht?
- **Q** `Q-43-03` — Gehört das LLM-Gate in dasselbe Projekt oder in ein eigenes?

## 44-siem-konzept-rollen — SIEM-Konzept maschinenunabhängig: fünf Rollen, sechs Invarianten
*10 Nuggets, 3 offene Fragen*

- **D** `D-44-01` (decided) — Das Konzept wird in fünf Rollen geschnitten: Quelle, Sender, Sammler, Auswerter, Melder. Die Schnittstelle zwischen je zwei Rollen ist ein Vertrag, keine Hostgrenze.
- **D** `D-44-02` (decided) — Invariante I1: kein stiller Verlust. Jeder Sender hat einen begrenzten Puffer, einen Rückstandszähler und einen Alarm, wenn die Übertragung ausbleibt.
- **D** `D-44-03` (decided) — Invariante I2: der Sammler eines Streams ist nie der Produzent dieses Streams.
- **D** `D-44-04` (decided) — Invariante I3: der Produzent öffnet keinen eingehenden Port für die Überwachung; die Verbindung geht immer von ihm aus.
- **D** `D-44-05` (decided) — Invariante I4: der Quell-Zeitstempel bleibt unverändert, und alle beteiligten Hosts müssen zeitsynchron sein (NTP), sonst ist Korrelation wertlos.
- **D** `D-44-06` (decided) — Invariante I5: Ereignisse werden strukturiert erzeugt (SYSLOG_IDENTIFIER, PRIORITY, UNIT, UID), nicht als Freitext, den der Auswerter parst.
- **D** `D-44-07` (decided) — Invariante I6: keine Secrets, Tokens oder Schlüssel im Log; der Sender maskiert, was maskierbar ist, und die Quelle protokolliert keine Kommandozeilen mit Credentials.
- **R** — *verworfen:* Die Rollen an Maschinen binden (z. B. 'q958 sammelt, Unraid speichert'), weil das heute die vorhandenen Hosts sind.
- **C** — korrigiert: Die zentrale Schicht ist eine Rolle. Wo sie liegt, ist eine Platzierungsentscheidung; q958 kann sie für fremde Streams übernehmen, aber nie für den eigenen.
- **C** — korrigiert: VictoriaLogs nimmt systemd-journal-upload direkt an. Beleg: docs.victoriametrics.com/victorialogs/data-ingestion/journald/ — '[Upload] URL=http://localhost:9428…
- **Q** `Q-44-01` — Welches Transportprotokoll gilt für S→Sammler?
- **Q** `Q-44-02` — Wo liegt der Sammler für den q958-Stream — und gibt es überhaupt einen zweiten Host, der die Rolle tragen kann?
- **Q** `Q-44-03` — Welche Felder machen ein Ereignis auswertbar — und werden sie an der Quelle gesetzt oder im Sammler angereichert?

## 45-q958-standalone-siem — q958 Standalone-SIEM: alle Rollen auf einem Host, bewusste Abweichung von I2
*6 Nuggets, 3 offene Fragen*

- **D** `D-45-01` (decided) — q958 betreibt ein Standalone-SIEM: alle fünf Rollen lokal, ohne Datenabfluss an einen anderen Host.
- **D** `D-45-02` (decided) — Speicher bleibt systemd-journald. Keine zweite Log-Datenbank auf q958 (kein VictoriaLogs, kein Loki, kein Graylog).
- **D** `D-45-03` (decided) — Erkennung erfolgt mit Kernel- und systemd-Mitteln plus CrowdSec; Alarmierung über den vorhandenen ntfy-Pfad.
- **R** — *verworfen:* VictoriaLogs auch auf q958 betreiben, um 'dasselbe wie auf Unraid' zu haben.
- **R** — *verworfen:* Vector als Sender einsetzen, weil das der übliche Weg zu VictoriaLogs sei.
- **C** — korrigiert: Falsch. VictoriaLogs implementiert den Empfang des journald-Exportformats; systemd-journal-upload sendet direkt dorthin. Die Aussage betraf außerdem das VPS-Pro…
- **Q** `Q-45-01` — Welche Ereignisse lösen einen Alarm aus — und welche bleiben still im Journal?
- **Q** `Q-45-02` — Wie wird die I2-Verletzung abgefedert — reicht ein periodischer Export von Journal-Digests an einen anderen Host?
- **Q** `Q-45-03` — Reicht journald-Retention (500 MB / 2 Wochen) für eine SIEM-Auswertung, oder braucht es mehr Tiefe?

## 46-siem-q958-design — SIEM-q958: Entwurf — Kernel liefert, systemd speichert, ein Timer korreliert
*10 Nuggets, 3 offene Fragen*

- **D** `D-46-00` (decided) — Zielsystem ist verbindlich q958 (Fujitsu, NixOS). Nobara-PC ist NICHT Ziel. Betrieb vollständig standalone, Konfiguration deklarativ über die bestehende Flake, keine externe Abhängigkeit.
- **D** `D-46-01` (decided) — Datenbasis sind drei Quellen, die schon existieren: Linux-Audit (Kernel), nftables-log (Kernel), journald (systemd). Kein zweiter Speicher.
- **D** `D-46-02` (decided) — Erkennung und Korrelation laufen als systemd-Timer mit einem Skript und einer Zustandsdatei — kein dauerhaft laufender Dienst.
- **D** `D-46-03` (decided) — Alarmierung geht über den vorhandenen ntfy-Pfad; jeder Alarm enthält die Belegstellen (Unit, Zeit, Anzahl, Journal-Abfrage).
- **D** `D-46-04` (decided) — Das LLM-Gate sitzt hinter der Korrelation und ist optional: fällt es aus, wird der regelbasierte Bericht trotzdem zugestellt.
- **D** `D-46-05` (proposed) — Tamper-Evidence kommt von journald selbst: Forward Secure Sealing aktivieren (Seal=yes), Schlüssel per journalctl --setup-keys, Verifikation im Timer.
- **D** `D-46-06` (decided) — Die Überwachung überwacht sich selbst: Heartbeat-Datei, Alarm wenn der Timer ausbleibt oder ein Lauf null Ereignisse sieht.
- **R** — *verworfen:* Eine LLM dauerhaft über alle Logs laufen lassen und Auffälligkeiten 'erkennen' lassen.
- **R** — *verworfen:* Einen eigenen Dauerprozess oder Agenten (Vector, Fluent Bit) als Collector aufsetzen.
- **R** — *verworfen:* Ein Dashboard (Grafana/Perses) als Teil des SIEM aufbauen.
- **Q** `Q-46-02` — Welche Ereignisse lösen einen Alarm aus (Ereignisliste mit Schweregrad)?
- **Q** `Q-46-03` — Welche LLM, mit welchem Kosten- und Datenrahmen — und was wird vor dem Versand maskiert?
- **Q** `Q-46-04` — Wie lange werden Vorfälle aufbewahrt — und wo, wenn journald nur 2 Wochen hält?

## 47-siem-standalone-oder-hybrid — A/B/C: Standalone, Hybrid, zentral — und warum die Frage zwei Ziele vermischt
*5 Nuggets, 3 offene Fragen*

- **D** `D-47-01` (decided) — Zwei Ziele werden getrennt behandelt: T1 Erkennung nachträglicher Manipulation (billig), T2 Bewahrung des Log-Inhalts (teuer). T1 kommt zuerst.
- **D** `D-47-02` (decided) — FSS deckt nur rückwirkende Änderung ab, nicht Fälschung nach Übernahme: der Seal-Key liegt auf q958. Das wird als Grenze dokumentiert, nicht als Allheilmittel verkauft.
- **R** — *verworfen:* Sofort auf B umstellen, weil ein externer SIEM-Server 'einen erheblichen Sicherheitsgewinn' bringt.
- **R** — *verworfen:* Unraid als externen Zeugen nehmen, weil dort schon VictoriaLogs läuft.
- **C** — korrigiert: Er reduziert sie nur, wenn er (a) härter ist als der überwachte Host, (b) keine Rückverbindung hat und (c) Inhalte tatsächlich bewahrt. Für die reine Manipulati…
- **Q** `Q-47-01` — Bleibt es bei Scope A (standalone) oder wird auf B (hybrid) erweitert?
- **Q** `Q-47-02` — Wenn B: welcher Host trägt die Zeugenrolle — und ist er wirklich härter als q958?
- **Q** `Q-47-03` — Wie viel Beweis braucht es: nur 'es gab X Ereignisse' (Digest) oder den Inhalt der Ereignisse?

## 48-crowdsec-vs-fail2ban — CrowdSec oder fail2ban: die Frage ist nicht Ressourcen, sondern ob der Bouncer etwas tut
*4 Nuggets, 3 offene Fragen*

- **D** `D-48-01` (decided) — Vor jeder Ablösung wird gemessen, ob CrowdSec auf q958 Entscheidungen erzeugt und was der Dienst an Speicher hält.
- **D** `D-48-02` (decided) — Es bleibt bei genau einem Ban-Engine. Ein Parallelbetrieb CrowdSec + fail2ban ist ausgeschlossen, unabhängig von der Wahl.
- **R** — *verworfen:* fail2ban allein wegen des geringeren Speicherbedarfs wieder einführen.
- **C** — korrigiert: CrowdSec ist gesetzt, weil ADR-516 genau einen Edge-Bouncer verlangt und die Engine die Caddy-Logs ohne Zusatzparser liest. Das ist eine Entscheidung mit Begrün…
- **Q** `Q-48-01` — Wie viele Entscheidungen hat CrowdSec auf q958 in den letzten 30 Tagen erzeugt, und welcher Anteil kam von Caddy-Logs?
- **Q** `Q-48-02` — Braucht es überhaupt einen Edge-Bouncer, wenn nftables-Zonen plus Caddy-Rate-Limit (20/min Login) bereits greifen?
- **Q** `Q-48-03` — Ist die Community-Blocklist (CTI) gewollt? Sie wäre der einzige Grund, der fail2ban strukturell nicht leisten kann — kostet aber eine externe Anbindung.

