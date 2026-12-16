/// Tokens from a template, for procedural macros (Rust's `quote`).
///
/// ```vertex
/// import { TokenStream, Ident } from "macros"
/// import { quote } from "quote"
///
/// func getter(name: &Ident, ty: &TokenStream) -> TokenStream {
///     quote {
///         public func #name(&self) -> &#ty {
///             &self.#name
///         }
///     }
/// }
/// ```
///
/// `#name` writes a variable's tokens, through `macros.ToTokens`. `#(…)*`
/// repeats what's inside for each element of the variables in it that
/// repeat: an iterator, a `Vec`, a slice or an array. Any other variable in
/// it must be `ToTokens`, and is the same each time. At least one must
/// repeat, and it stops at the shortest. `#(…),*` puts a `,` (or any one
/// token) between the repetitions.
///
/// The template's line breaks are kept, so the tokens read as the template
/// does: a statement that starts a line in the template starts one in the
/// output, and a `#name` that starts a line starts its tokens on one.
package quote

import { Delimiter, Diagnostic, Group, Ident, Literal, Span, TokenStream, TokenTree } from "macros"

/// `quote { template }` (or with `(…)` or `[…]`): the template's tokens,
/// as a `TokenStream`, at the macro's call site.
@macro
public func quote(input: TokenStream) -> TokenStream {
    expand(input.trees(), None)
}

/// `quoteSpanned(span => template)`: as `quote`, with every token at `span`,
/// which must be a `macros.Span`.
@macro
public func quoteSpanned(input: TokenStream) -> TokenStream {
    let trees = input.trees()
    var i: uint = 0
    while i + 1 < trees.len() && !(isPunct(&trees[i], '=') && isPunct(&trees[i + 1], '>')) {
        i += 1
    }
    if i == 0 || i + 1 >= trees.len() {
        Diagnostic.error(Span.callSite(), "write `quoteSpanned(span => tokens)`").emit()
        return TokenStream.new()
    }
    let span: TokenStream = trees[..i].iter().cloned().collect()
    expand(&trees[i + 2..], Some(span.toString()))
}

/// `formatIdent("visit{}", name)`: a name made with `format`, at the call
/// site (Rust's `format_ident!`).
@macro
public func formatIdent(input: TokenStream) -> TokenStream {
    let text = format("macros.Ident.new(format({input}).asStr(), macros.Span.callSite())")
    hygienic(text.asStr())
}

func isPunct(t: &TokenTree, ch: char) -> bool {
    match t {
        TokenTree.Punct(p) => p.asChar() == ch
        _ => false
    }
}

func expand(template: &[TokenTree], span: Option<String>) -> TokenStream {
    var g = Gen { out: String.new(), next: 0, spanned: span.isSome(), failed: false }
    g.out.pushStr("{\nvar __vsc_quote_s = macros.TokenStream.new()\n")
    if let Some(s) = span {
        g.out.pushStr(format("let __vsc_quote_span: macros.Span = {s}\n").asStr())
    }
    g.stream(template, "__vsc_quote_s")
    g.out.pushStr("__vsc_quote_s\n}")
    if g.failed {
        return TokenStream.new()
    }
    hygienic(g.out.asStr())
}

/// `text` as tokens, with `quote`'s own variables hidden from the caller's.
func hygienic(text: &string) -> TokenStream {
    let tokens: TokenStream = match text.parse() {
        Ok(t) => t
        Err(e) => panic("quote made tokens it can't read back ({}): {}", e, text)
    }
    hide(tokens)
}

/// `tokens`, with the names `quote` makes for itself at `mixedSite()`, where
/// the caller's code can't see them.
func hide(tokens: TokenStream) -> TokenStream {
    var out = TokenStream.new()
    for t in tokens {
        out.push(match t {
            TokenTree.Ident(i) => {
                var i = i
                if i.name().startsWith("__vsc_quote") {
                    i.setSpan(Span.mixedSite())
                }
                TokenTree.Ident(i)
            }
            TokenTree.Group(g) => {
                var inner = hide(g.stream())
                TokenTree.Group(Group.withSpans(g.delimiter(), inner, g.spanOpen(), g.spanClose(), g.span(), g.startsLine(), g.closeStartsLine()))
            }
            other => other
        })
    }
    out
}

/// Writes the code that builds the template's tokens.
struct Gen {
    out: String
    next: uint
    spanned: bool
    failed: bool
}

implement Gen {
    func fresh(&mut self) -> uint {
        self.next += 1
        self.next
    }

    func emit(&mut self, line: &string) {
        self.out.pushStr(line)
        self.out.push('\n')
    }

    /// Code appending `trees` to the stream in the variable `target`.
    func stream(&mut self, trees: &[TokenTree], target: &string) {
        var run: Vec<TokenTree> = Vec.new()
        var i: uint = 0
        while i < trees.len() {
            let t = &trees[i]
            // `#name`
            if isPunct(t, '#')
                && let Some(TokenTree.Ident(name)) = trees.get(i + 1)
            {
                self.flush(&mut run, target)
                self.emit(format("macros.quoteInterp(&mut {target}, &{name}, {})", t.startsLine()).asStr())
                i += 2
                continue
            }
            // `#(…)*` and `#(…)sep*`
            if isPunct(t, '#')
                && let Some(TokenTree.Group(g)) = trees.get(i + 1)
                && g.delimiter() == Delimiter.Parenthesis
            {
                self.flush(&mut run, target)
                i += 2
                var separator: Option<TokenTree> = None
                if i < trees.len() && isPunct(&trees[i], '*') {
                    i += 1
                } else if i + 1 < trees.len() && isPunct(&trees[i + 1], '*') {
                    separator = Some(trees[i].clone())
                    i += 2
                } else {
                    Diagnostic.error(g.span(), "after `#(…)` write `*`, or one separator token and `*`: `#(…),*`").emit()
                    self.failed = true
                    return
                }
                self.repeat(g, separator, target)
                continue
            }
            // A group with something to fill in is built around its inside.
            if let TokenTree.Group(g) = t
                && fillsIn(g.trees())
            {
                self.flush(&mut run, target)
                let inner = format("__vsc_quote_g{}", self.fresh())
                self.emit("{")
                self.emit(format("var {inner} = macros.TokenStream.new()").asStr())
                self.stream(g.trees(), inner.asStr())
                let delimiter = match g.delimiter() {
                    Delimiter.Parenthesis => "Parenthesis"
                    Delimiter.Brace => "Brace"
                    Delimiter.Bracket => "Bracket"
                    Delimiter.None => "None"
                }
                if self.spanned {
                    self.emit(format(
                        "macros.quoteGroupSpanned(&mut {target}, macros.Delimiter.{delimiter}, {inner}, {}, {}, __vsc_quote_span)",
                        g.startsLine(),
                        g.closeStartsLine()
                    ).asStr())
                } else {
                    self.emit(format(
                        "macros.quoteGroup(&mut {target}, macros.Delimiter.{delimiter}, {inner}, {}, {})",
                        g.startsLine(),
                        g.closeStartsLine()
                    ).asStr())
                }
                self.emit("}")
                i += 1
                continue
            }
            run.push(t.clone())
            i += 1
        }
        self.flush(&mut run, target)
    }

    /// Code appending the tokens of `run`, as written.
    func flush(&mut self, run: &mut Vec<TokenTree>, target: &string) {
        if run.isEmpty() {
            return
        }
        let starts = run[0].startsLine()
        let tokens: TokenStream = run.drain(..).collect()
        let text = Literal.string(tokens.toString().asStr())
        if self.spanned {
            self.emit(format("macros.quoteTextSpanned(&mut {target}, {text}, {starts}, __vsc_quote_span)").asStr())
        } else {
            self.emit(format("macros.quoteText(&mut {target}, {text}, {starts})").asStr())
        }
    }

    /// Code for `#(…)sep*`, as Rust's `quote` writes it: each variable in it
    /// is bound through `quoteIntoIter` (an iterator, a collection's
    /// elements, or a value that's the same every time), and the inside is
    /// repeated until one of them runs out.
    func repeat(&mut self, group: &Group, separator: Option<TokenTree>, target: &string) {
        var vars: Vec<String> = Vec.new()
        collectVars(group.trees(), &mut vars)
        if vars.isEmpty() {
            Diagnostic.error(group.span(), "`#(…)*` repeats once per element of the `#variables` inside it, and this one has none").emit()
            self.failed = true
            return
        }
        let n = self.fresh()
        self.emit("{")
        self.emit(format("let __vsc_quote_has{n} = macros.ThereIsNoIteratorInRepetition").asStr())
        for v in vars.iter() {
            self.emit(format("let (__vsc_quote_v, __vsc_quote_i) = {v}.quoteIntoIter()").asStr())
            self.emit(format("var {v} = __vsc_quote_v").asStr())
            self.emit(format("let __vsc_quote_has{n} = __vsc_quote_has{n} | __vsc_quote_i").asStr())
        }
        // A type error, unless a variable repeats.
        self.emit(format("macros.quoteCheckRepeats(__vsc_quote_has{n})").asStr())
        if separator.isSome() {
            self.emit(format("var __vsc_quote_k{n}: uint = 0").asStr())
        }
        self.emit("loop {")
        for v in vars.iter() {
            self.emit(format("let {v} = match {v}.quoteNext() {{").asStr())
            self.emit("Option.Some(__vsc_quote_x) => macros.RepInterp(__vsc_quote_x)")
            self.emit("Option.None => break")
            self.emit("}")
        }
        if let Some(sep) = separator {
            let text = Literal.string(TokenStream.from(sep).toString().asStr())
            self.emit(format("if __vsc_quote_k{n} > 0 {{ macros.quoteText(&mut {target}, {text}, false) }}").asStr())
            self.emit(format("__vsc_quote_k{n} += 1").asStr())
        }
        self.stream(group.trees(), target)
        self.emit("}")
        self.emit("}")
    }
}

/// Whether `trees` hold a `#name` or a `#(…)`.
func fillsIn(trees: &[TokenTree]) -> bool {
    var i: uint = 0
    while i < trees.len() {
        match &trees[i] {
            TokenTree.Group(g) => {
                if fillsIn(g.trees()) {
                    return true
                }
            }
            TokenTree.Punct(p) => {
                if p.asChar() == '#' {
                    match trees.get(i + 1) {
                        Some(TokenTree.Ident(_)) => return true
                        Some(TokenTree.Group(_)) => return true
                        _ => {}
                    }
                }
            }
            _ => {}
        }
        i += 1
    }
    false
}

/// The `#names` in `trees`, each once, in order.
func collectVars(trees: &[TokenTree], vars: &mut Vec<String>) {
    var i: uint = 0
    while i < trees.len() {
        match &trees[i] {
            TokenTree.Group(g) => collectVars(g.trees(), vars)
            TokenTree.Punct(p) => {
                if p.asChar() == '#'
                    && let Some(TokenTree.Ident(name)) = trees.get(i + 1)
                {
                    let n = name.toString()
                    if !vars.contains(&n) {
                        vars.push(n)
                    }
                }
            }
            _ => {}
        }
        i += 1
    }
}
