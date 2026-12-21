# content

JSON data files, one folder per type and one object per file: `content/<type>s/<id>.json`. Each file must pass `schemas/<type>.schema.json`, and its `id` must match its filename. Check with `make test-content`.

See `docs/decisions/0004-content-layout.md`. The files here now are design-doc **examples** until each type is designed.
