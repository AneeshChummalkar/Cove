# Cove Lens and Cursor Runtime

Status: product and architecture specification. This document does not claim that Lens is implemented. Production APIs, supported applications, and platform-specific behavior must be validated during implementation.

## Purpose

Cove Lens is the cursor-aware contextual intelligence surface for Cove. It brings assistance to the content the user is working with, through a compact pop-up near the pointer or selection.

The cursor runtime is the interaction surface; the context broker and reasoning engine provide the intelligence. Lens must not become a covert screen monitor or a source of unsolicited interruptions.

## Core Experience

When the user selects text or hovers over a supported content region, Cove may display a small contextual affordance. The user explicitly chooses an action such as:

- Summarize
- Explain
- Simplify
- Extract key points or structured data
- Ask a question about this content
- Save a note
- Send selected context to a Mission

The first implementation should prioritize explicit text selection and supported document extraction. Hover-only inference is a later enhancement because arbitrary applications do not expose reliable semantic regions through a universal API.

## Supported Context Types — Target

| Context | Lens actions | Grounding requirement |
| --- | --- | --- |
| PDF | Summarize page/selection, explain, extract, ask | Page number and selected text/source span |
| Webpage | Summarize article/selection, explain, extract | URL, page title, selected text |
| Code editor | Explain selection, inspect visible diagnostics, suggest a patch | File path, selected range, diagnostic source |
| Email | Summarize selected message/thread, draft a reply | Message/thread reference; drafts require user review |
| Spreadsheet | Explain formula, summarize selected range | Workbook/sheet and cell range |

Availability depends on the active app, permissions, and quality of the context source. Unsupported contexts must fail gracefully rather than guess.

## Interaction Model

1. **Detect:** Identify the active application and a supported selection or semantic target using permitted APIs.
2. **Check policy:** Determine whether this app and content type are allowed.
3. **Preview:** Show a small Lens affordance without transmitting or storing content.
4. **Invoke:** User chooses an action or asks a question.
5. **Collect minimum context:** Retrieve only the selected passage, page, visible diagnostic, or requested scope.
6. **Reason:** Send context to the configured local or cloud model according to the user's settings.
7. **Present:** Show a concise answer with source references where available.
8. **Act only on request:** Any write, send, edit, or external side effect passes through the shared permission broker.

Hovering alone is not consent to execute an action, persist content, or send content to a cloud provider.

## PDF Requirements

- Extract text with stable page mapping.
- Support page-level and selection-level context.
- Include page citations in summaries and answers.
- Clearly indicate when a PDF is scanned or extraction is incomplete.
- Use OCR only when required and permitted.
- Keep generated explanation distinct from statements found in the document.
- Never fabricate a page reference.
- For large documents, retrieve relevant passages rather than indiscriminately sending the entire file.

## Cursor Pop-up Requirements

- Appear near the pointer or selection without covering important content.
- Remain compact and dismissible.
- Support keyboard invocation and accessibility.
- Avoid flicker, repeated triggering, and pointer-chasing.
- Provide pause, snooze, and per-application disable controls.
- Expose why Lens appeared and what context it used.
- Respect reduced motion and system appearance settings.

## Runtime States

| State | Meaning |
| --- | --- |
| idle | No context is being collected. |
| candidate | A supported context target has been detected locally. |
| preview | Lens affordance is visible; no action has started. |
| collecting | Minimum permitted context is being retrieved. |
| thinking | The selected request is being processed. |
| presenting | Result and source references are displayed. |
| permission required | A consequential follow-up action needs approval. |
| paused | Lens is disabled temporarily or for this app. |
| error | Context is unavailable or processing failed. |

## Privacy and Restricted Surfaces

Lens must not collect context from the following by default:

- Password managers and credential dialogs.
- Banking, payment, and financial account surfaces.
- Private/incognito browsing sessions.
- Operating-system security prompts.
- Authentication and recovery-code screens.

The user must be able to disable Lens globally or per application. Context should be processed ephemerally unless the user explicitly saves it. Saving to long-term memory is a separate action with separate controls.

## Failure Behavior

- If selected text cannot be retrieved, ask the user to select or paste the content.
- If page mapping is unavailable, state that page citations cannot be provided.
- If the application is unsupported, say so and offer a manual selection workflow.
- If model output cannot be grounded, label uncertainty and avoid presenting it as document fact.
- If a tool action fails, report failure rather than implying success.

## Success Metrics

- Correct context-target detection.
- Low false-popup and dismissal rates.
- Summary and answer accuracy against source content.
- Correct PDF page-reference rate.
- Restricted-surface block rate.
- Time from invocation to useful result.
- User ability to understand, pause, and disable Lens.
