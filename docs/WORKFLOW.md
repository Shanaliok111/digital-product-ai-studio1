# MVP workflow

1. Create a project with market, product type and target buyer.
2. Add at least one source URL and manually record what was observed. Keep demand and competition fields evidence-based.
3. Write a product brief.
4. Brief enters `awaiting_approval` state. Draft generation is blocked.
5. User explicitly approves. Only then can generation proceed.
6. Generation requires `OPENAI_API_KEY` and at least one saved research source.
7. Export generated draft to PDF (US Letter or A4 via API).

## API routes

- `GET /health`
- `GET /projects`
- `POST /projects`
- `GET /projects/{id}`
- `POST /projects/{id}/evidence`
- `POST /projects/{id}/brief`
- `POST /projects/{id}/approval`
- `POST /projects/{id}/generate-draft`
- `GET /projects/{id}/export/pdf?size=letter|a4`
- `GET /projects/{id}/listing`
