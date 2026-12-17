# quote

Token templating for [Vertex](https://github.com/vertex-language/vertex) procedural macros, building `macros.TokenStream` values directly from Vertex syntax templates with `#var` interpolation, `#(...)*` repetitions, and span control.

## Installation

Install [Vertex](https://github.com/vertex-language/vertex) if you haven't yet:

```bash
# Linux and macOS
curl -fsSL https://vertex-language.github.io/install.sh | sh
```

```powershell
# Windows (PowerShell)
irm https://vertex-language.github.io/install.ps1 | iex
```

Then add `quote` to your macro module:

```bash
vertex add quote
```

## Usage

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

Or add `quote` manually in `vs.mod`:

```pkl
deps {
    quote = "*"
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

## Testing

```bash
vertex test
```

## License

MIT — see [LICENSE](LICENSE).
