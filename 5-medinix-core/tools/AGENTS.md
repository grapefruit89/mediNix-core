# Werkzeuge (5-medinix-core/tools)

- Hier liegen ausschließlich Nicht-Module (`kind: tool` oder `kind: library`).
- Werkzeuge werden per `import` von Modulen oder direkt per CLI genutzt, nicht
  automatisch vom NixOS-Modulsystem geladen.
- Konkrete Host- oder Site-Werte sind in diesem Ordner verboten; die
  Host-Hygiene-Prüfung gilt auch hier.
- Keine neue Datei ohne passenden `kind`-Header in `docs/gesetz/05-profil.md` §5.
