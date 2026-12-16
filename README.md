# quote

Tokens from a template, for procedural macros in Vertex, after Rust's
[quote](https://github.com/dtolnay/quote).

```vertex
import { TokenStream, Ident } from "macros"
import { quote, formatIdent } from "quote"

func getter(name: &Ident, ty: &TokenStream) -> TokenStream {
    quote {
        public func #name(&self) -> &#ty {
            &self.#name
        }
    }
}
```

- `quote { … }` turns a template into a `macros.TokenStream`, substituting
  `#name` through `macros.ToTokens` and `#(…)*` / `#(…),*` repetitions over
  iterators and collections.
- `quoteSpanned(span => …)` gives every uninterpolated token `span`.
- `formatIdent("…", args)` builds an `Ident` from a format string.
- Line breaks from the template are preserved on the produced tokens.

## License

[MIT](LICENSE). It's ported from quote, by David Tolnay and its contributors,
which is offered under MIT or Apache 2.0 and used here under MIT.
