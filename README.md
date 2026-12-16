# quote

Token templating for Vertex procedural macros. Build `macros.TokenStream` values directly from Vertex syntax templates with `#var` interpolation, `#(...)*` repetitions, and span control.

## Installation

Add `quote` to your macro module's `vs.mod`:

```text
require quote git https://github.com/vertex-language/quote
```

Or with the CLI:

```bash
vertex add quote --git https://github.com/vertex-language/quote
```

## Examples

### Generating Methods with Interpolation

`#name` substitutes any value implementing `macros.ToTokens`, preserving line breaks from the template:

```vertex
import { TokenStream, Ident } from "macros"
import { quote } from "quote"

func getter(name: &Ident, ty: &TokenStream) -> TokenStream {
    quote {
        public func #name(&self) -> &#ty {
            &self.#name
        }
    }
}
```

### Repetitions and `formatIdent`

Use `#(...)*` (or `#(...),*` with a separator token) to expand slices, `Vec`s, arrays, or iterators, and `formatIdent` to synthesize new identifiers:

```vertex
import { Ident, TokenStream } from "macros"
import { quote, formatIdent } from "quote"

func fieldNames(tyName: &Ident, fields: &[Ident]) -> TokenStream {
    let fnName = formatIdent("fieldsOf{}", tyName)
    let labels: Vec<string> = fields.iter().map(func(f) { f.name().toString() }).collect()
    quote {
        public func #fnName() -> &[&static string] {
            &[#(#labels),*]
        }
    }
}
```

### Preserving Spans with `quoteSpanned`

Attach a specific `macros.Span` to generated tokens so compiler diagnostics point directly at the source token that caused them:

```vertex
import { Span, TokenStream } from "macros"
import { quoteSpanned } from "quote"

func assertCopy(span: Span, ty: &TokenStream) -> TokenStream {
    quoteSpanned(span =>
        func _assertCopy<T: Copy>() {}
        _assertCopy<#ty>()
    )
}
```

## Exports

- `quote { ... }` — expands a token template into a `macros.TokenStream` at the call site.
- `quoteSpanned(span => ...)` — expands a token template with every emitted token tagged at `span`.
- `formatIdent("...", args...)` — creates a `macros.Ident` from a format string at the call site.

## License

MIT — see [LICENSE](LICENSE).
