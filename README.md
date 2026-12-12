# cat-health-interface
CHI = Cat Health Interface

A cat health tracking app for helping owners stay on top of their cat's care. Log your pet's habits, such as feedings, weight and fecal data.

A cat can be managed by several people: a parent invites another parent by email, and once they accept, both see and keep the same cat's records. See [Shared management of cats](docs/shared-cats.md).

## Architecture

```mermaid
flowchart LR
    ios["<b>Frontend iOS</b><br/>(SwiftUI)"]
    web["<b>Frontend Web</b><br/>(React)"]
    backend["<b>Backend</b><br/>(Python/FastAPI)<br/>"]
    db["<b>Database</b><br/>(PostgreSQL)"]

    ios --> backend
    web --> backend
    backend --> db

    classDef frontend fill:#E6F7FF,stroke:#1D4ED8,stroke-width:2px,color:#0F172A,rx:8,ry:8;
    classDef backend fill:#EEFCE8,stroke:#15803D,stroke-width:2px,color:#0F172A,rx:8,ry:8;
    classDef database fill:#FFF7E6,stroke:#C2410C,stroke-width:2px,color:#0F172A,rx:8,ry:8;

    class ios,web frontend;
    class backend backend;
    class db database;

    linkStyle 0,1,2 stroke:#475569,stroke-width:2px;
```

The backend and PostgreSQL run on a single self-hosted server.

## Development

1. Start the Python backend locally. See `backend/README.md` for details.
2. Start either the web frontend (`frontend-web/README.md`) or the iOS app (`frontend-ios/README.md`) locally.
