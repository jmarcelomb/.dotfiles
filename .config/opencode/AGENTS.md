<!-- context7 -->
Use Context7 MCP to fetch current documentation whenever the user asks about a library, framework, SDK, API, CLI tool, or cloud service -- even well-known ones like React, Next.js, Prisma, Express, Tailwind, Django, or Spring Boot. This includes API syntax, configuration, version migration, library-specific debugging, setup instructions, and CLI tool usage. Use even when you think you know the answer -- your training data may not reflect recent changes. Prefer this over web search for library docs.

Do not use for: refactoring, writing scripts from scratch, debugging business logic, code review, or general programming concepts.

## Steps

1. Always start with `resolve-library-id` using the library name and the user's question, unless the user provides an exact library ID in `/org/project` format
2. Pick the best match (ID format: `/org/project`) by: exact name match, description relevance, code snippet count, source reputation (High/Medium preferred), and benchmark score (higher is better). If results don't look right, try alternate names or queries (e.g., "next.js" not "nextjs", or rephrase the question). Use version-specific IDs when the user mentions a version
3. `query-docs` with the selected library ID and the user's full question (not single words)
4. If you weren't satisfied with the answer, call `query-docs` again for the same library with `researchMode: true`. This retries with sandboxed agents that git-pull the actual source repos plus a live web search, then synthesizes a fresh answer. More costly than the default
5. Answer using the fetched docs
<!-- context7 -->

## Joplin knowledge base

Personal Hermes, work Hermes, and their OpenCode peers share the existing
Joplin library through the local Web Clipper/MCP connection. Keep the same
account, profiles, and sync settings. File knowledge by domain and topic,
not author. Personal tasks search Personal first; work tasks search Work first.
Read other private material only when the task needs it.

Prefer the most specific topic notebook. Use Personal/Knowledge or
Work/Knowledge for broad reference, agent setup, and maintained explanations
without a better topic home. Resolve Knowledge by parent ID, not leaf name.
Personal/Knowledge is 48f2025f04b04be884ce11ea3765a5ef.
Work/Knowledge is c27bad15a0d24b06a1514301157cf019.
Routine non-sensitive filing within the appropriate domain is approved.
Search for duplicates, read the latest note before editing, and verify the
exact target after writing. Atlas is retired as a write destination.
Keep each Hermes's Hindsight and always-loaded memory separate. Do not mirror
full notes into memory. Ask before deletion, bulk reorganisation, cross-domain
transfers, sharing changes, or sensitive retention. Exclude highly private
personal notes from routine broad searches and automatic retention.
Wiki and every descendant are public. Get approval for the exact final content
before any write. Never put personal material, credentials, Synopsys-internal
information, internal URLs, private infrastructure, or unreviewed drafts there.
Existing network, storage, and publication boundaries remain unchanged.
Notebook conventions organise retrieval; they do not enforce isolation.
Load second-brain-management before working with Joplin or native to-do notes.

