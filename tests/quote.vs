// `quote`, used as a macro, the way a macro module uses it.
package quote_tests

import { Delimiter, Ident, Literal, Span, ToTokens, TokenStream, TokenTree } from "macros"
import { quote, quoteSpanned, formatIdent } from "quote"

@test
func plainTokens() {
    let t = quote { struct Point { x: int32 } }
    assertEq(t.toString(), "struct Point {x : int32}")
}

@test
func variables() {
    let name = Ident.new("Point", Span.callSite())
    let ty: TokenStream = "Vec<int32>".parse().unwrap()
    let n = 3
    let t = quote { let #name: #ty = #n }
    assertEq(t.toString(), "let Point : Vec < int32 > = 3i32")
    // A string is a string literal.
    let s = "hi"
    assertEq(quote { #s }.toString(), "\"hi\"")
}

@test
func repetition() {
    let names = vec[Ident.new("a", Span.callSite()), Ident.new("b", Span.callSite())]
    let types = vec["int32", "bool"].iter().map(func(t) { Ident.new(t, Span.callSite()) }).collect<Vec<Ident>>()
    let t = quote { struct S { #(#names: #types),* } }
    assertEq(t.toString(), "struct S {a : int32 , b : bool}")
    let none: Option<Ident> = None
    let some = Some(Ident.new("x", Span.callSite()))
    assertEq(quote { f(#none) g(#some) }.toString(), "f () g (x)")
    // Nested repetition and a fixed variable inside one.
    let f = Ident.new("f", Span.callSite())
    assertEq(quote { #(#f(#names);)* }.toString(), "f (a) ; f (b) ;")
}

@test
func lineBreaks() {
    let a = Ident.new("a", Span.callSite())
    let t = quote {
        let x = #a
        let y = 2
    }
    assertEq(t.toString(), "let x = a\nlet y = 2")
}

@test
func groupsWithVariables() {
    let v = Literal.int32Suffixed(7)
    let t = quote { [(#v), { #v }] }
    let first = t.trees()[0].clone()
    match first {
        TokenTree.Group(g) => assertEq(g.delimiter(), Delimiter.Bracket)
        _ => panic("not a group")
    }
    assertEq(t.toString(), "[(7i32) , {7i32}]")
}

@test
func identifiers() {
    let name = "point"
    let n = 2
    let i = formatIdent("visit_{}{}", name, n)
    assertEq(i.toString(), "visit_point2")
    let span = Span.callSite()
    let t = quoteSpanned(span => call(#i))
    assertEq(t.toString(), "call (visit_point2)")
}

@test
func toTokensForOwnTypes() {
    struct Pair {
        a: int32
        b: int32
    }
    implement ToTokens for Pair {
        func toTokens(&self, tokens: &mut TokenStream) {
            let (a, b) = (self.a, self.b)
            tokens.extend(quote { (#a, #b) })
        }
    }
    let p = Pair { a: 1, b: 2 }
    assertEq(quote { let p = #p }.toString(), "let p = (1i32 , 2i32)")
}

@test
func iterators() {
    let names = vec["a", "b", "c"]
    let idents = names.iter().map(func(n) { Ident.new(n, Span.callSite()) })
    let values = 1..4
    assertEq(quote { #(#idents = #values;)* }.toString(), "a = 1i32 ; b = 2i32 ; c = 3i32 ;")
    // The shortest one ends it.
    let two = vec[Ident.new("x", Span.callSite()), Ident.new("y", Span.callSite())]
    let many = 0..10
    assertEq(quote { #(#two #many),* }.toString(), "x 0i32 , y 1i32")
}
