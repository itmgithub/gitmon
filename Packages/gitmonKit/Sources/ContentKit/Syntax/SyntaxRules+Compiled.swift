//
//  SyntaxRules+Compiled.swift
//  ContentKit
//
//  Languages with braces and C-style comments.
//

extension SyntaxRules {

    /// `//` and `/* */` comments, and names with a capital as types.
    private static func braces(
        _ keywords: String, strings: [StringRule], attributes: String = "", nestedComments: Bool = false
    ) -> SyntaxRules {
        SyntaxRules(
            keywords: words(keywords), lineComments: [Units("//".utf16)],
            blockComments: [BlockComment("/*", "*/", nests: nestedComments)], strings: strings,
            hasTypes: true, attributePrefixes: Units(attributes.utf16)
        )
    }

    private static let quotes = [StringRule("\""), StringRule("'")]

    static let swift = braces(
        """
        actor any as associatedtype async await borrowing break case catch class consuming continue convenience
        default defer deinit didSet do dynamic else enum extension fallthrough false fileprivate final for func get
        guard if import in indirect infix init inout internal is isolated lazy let macro mutating nil nonisolated
        nonmutating open operator optional override package postfix precedencegroup prefix private protocol public
        repeat required rethrows return self Self set some static struct subscript super switch throw throws true
        try typealias unowned var weak where while willSet
        """,
        strings: [
            StringRule("#\"\"\"", "\"\"\"#", multiline: true, escapes: false),
            StringRule("#\"", "\"#", escapes: false),
            StringRule("\"\"\"", multiline: true, interpolation: "\\("),
            StringRule("\"", interpolation: "\\("),
        ],
        attributes: "@#", nestedComments: true
    )

    static let cFamily = braces(
        """
        alignas alignof auto bool break case catch char char16_t char32_t class concept const consteval constexpr
        constinit const_cast continue co_await co_return co_yield decltype default delete do double dynamic_cast
        else enum explicit export extern false final float for friend goto id if inline int long mutable namespace
        new nil noexcept nonatomic nullptr operator override private protected public readonly register
        reinterpret_cast requires restrict return self short signed sizeof static static_assert static_cast strong
        struct super switch template this thread_local throw true try typedef typeid typename union unsigned using
        virtual void volatile wchar_t weak while NULL YES NO BOOL
        """,
        strings: [StringRule("@\""), StringRule("\""), StringRule("'")], attributes: "@#"
    )

    static let cSharp = braces(
        """
        abstract as async await base bool break byte case catch char checked class const continue decimal default
        delegate do double else enum event explicit extern false finally fixed float for foreach get goto if
        implicit in init int interface internal is lock long nameof namespace new null object operator out override
        params partial private protected public readonly record ref required return sbyte sealed set short sizeof
        stackalloc static string struct switch this throw true try typeof uint ulong unchecked unsafe ushort using
        value var virtual void volatile when where while with yield
        """,
        strings: [
            StringRule("\"\"\"", multiline: true, escapes: false), StringRule("@\"", "\"", multiline: true, escapes: false),
        ] + quotes,
        attributes: "#"
    )

    static let java = braces(
        """
        abstract assert boolean break byte case catch char class const continue default do double else enum exports
        extends false final finally float for goto if implements import instanceof int interface long module native
        new non-sealed null package permits private protected public record requires return sealed short static
        strictfp super switch synchronized this throw throws transient true try var void volatile while yield
        """,
        strings: [StringRule("\"\"\"", multiline: true)] + quotes, attributes: "@"
    )

    static let kotlin = braces(
        """
        abstract actual annotation as break by catch class companion const constructor continue crossinline data
        delegate do else enum expect external false final finally for fun get if import in infix init inline inner
        interface internal is lateinit noinline null object open operator out override package private protected
        public reified return sealed set super suspend tailrec this throw true try typealias val value var vararg
        when where while
        """,
        strings: [
            StringRule("\"\"\"", multiline: true, escapes: false, interpolation: "${"),
            StringRule("\"", interpolation: "${"), StringRule("'"),
        ],
        attributes: "@", nestedComments: true
    )

    static let dart = braces(
        """
        abstract as assert async await base bool break case catch class const continue covariant default deferred do
        double dynamic else enum export extends extension external factory false final finally for get hide if
        implements import in int interface is late library mixin new null num on operator part required rethrow
        return sealed set show static super switch sync this throw true try typedef var void when while with yield
        """,
        strings: [
            StringRule("\"\"\"", multiline: true, interpolation: "${"), StringRule("'''", multiline: true, interpolation: "${"),
            StringRule("\"", interpolation: "${"), StringRule("'", interpolation: "${"),
        ],
        attributes: "@", nestedComments: true
    )

    static let go = braces(
        """
        any bool break byte case chan complex64 complex128 const continue default defer else error fallthrough false
        float32 float64 for func go goto if import int int8 int16 int32 int64 interface iota map nil package range
        return rune select string struct switch true type uint uint8 uint16 uint32 uint64 uintptr var
        """,
        strings: [StringRule("`", multiline: true, escapes: false)] + quotes
    )

    static let rust = braces(
        """
        as async await bool break char const continue crate dyn else enum extern f32 f64 false fn for i8 i16 i32 i64
        i128 if impl in isize let loop match mod move mut pub ref return self Self static str struct super trait true
        type u8 u16 u32 u64 u128 union unsafe use usize where while
        """,
        strings: [
            StringRule("r#\"", "\"#", multiline: true, escapes: false), StringRule("\"", multiline: true),
            StringRule("'", isCharacter: true),
        ],
        attributes: "#", nestedComments: true
    )

    static let javaScript = braces(
        """
        abstract any as async await boolean break case catch class const constructor continue debugger declare default
        delete do else enum export extends false finally for from function get if implements import in infer
        instanceof interface is keyof let namespace never new null number object of private protected public readonly
        return satisfies set static string super switch this throw true try type typeof undefined unknown var void
        while with yield
        """,
        strings: [StringRule("`", multiline: true, interpolation: "${")] + quotes, attributes: "@"
    )
}
