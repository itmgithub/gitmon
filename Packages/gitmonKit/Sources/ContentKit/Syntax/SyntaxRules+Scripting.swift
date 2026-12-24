//
//  SyntaxRules+Scripting.swift
//  ContentKit
//
//  Scripting languages, data formats and configuration files.
//

extension SyntaxRules {

    private static let hash = [Units("#".utf16)]
    private static let slashes = [Units("//".utf16)]
    private static let cComment = [BlockComment("/*", "*/")]
    private static let quotes = [StringRule("\""), StringRule("'")]

    static let python = SyntaxRules(
        keywords: words("""
            and as assert async await break case class continue def del elif else except False finally for from global
            if import in is lambda match None nonlocal not or pass raise return self True try while with yield
            """),
        lineComments: hash,
        strings: [StringRule("\"\"\"", multiline: true), StringRule("'''", multiline: true)] + quotes,
        hasTypes: true, attributePrefixes: Units("@".utf16)
    )

    static let ruby = SyntaxRules(
        keywords: words("""
            alias and attr_accessor attr_reader attr_writer begin break case class def do else elsif end ensure extend
            false for if in include module next nil not or private protected public raise redo require
            require_relative rescue retry return self super then true undef unless until when while yield
            """),
        lineComments: hash, commentsNeedSpace: true, blockComments: [BlockComment("\n=begin", "\n=end")],
        strings: [StringRule("\"", multiline: true, interpolation: "#{"), StringRule("'", multiline: true)],
        stringsNeedBoundary: true, hasTypes: true, attributePrefixes: Units("@".utf16)
    )

    static let php = SyntaxRules(
        keywords: words("""
            abstract and array as bool break callable case catch class clone const continue declare default do echo else
            elseif empty enum extends false final finally float fn for foreach function global goto if implements
            include include_once instanceof insteadof int interface isset list match mixed namespace new null or parent
            print private protected public readonly require require_once return self static string switch this throw
            trait true try unset use var void while xor yield
            """),
        lineComments: slashes + hash, commentsNeedSpace: true, blockComments: cComment, strings: quotes,
        stringsNeedBoundary: true, hasTypes: true, hasVariables: true
    )

    static let shell = SyntaxRules(
        keywords: words("""
            break case cd continue declare do done echo elif else esac eval exec exit export false fi for function if in
            local printf read readonly return select set shift source test then trap true unset until while
            """),
        lineComments: hash, commentsNeedSpace: true,
        strings: [StringRule("\"", multiline: true, interpolation: "$("), StringRule("'", multiline: true, escapes: false)],
        hasVariables: true, hyphenatedWords: true, hasHeredocs: true
    )

    static let dockerfile = SyntaxRules(
        keywords: words("""
            ADD ARG AS CMD COPY ENTRYPOINT ENV EXPOSE FROM HEALTHCHECK LABEL MAINTAINER ONBUILD RUN SHELL STOPSIGNAL
            USER VOLUME WORKDIR
            """),
        lineComments: hash, commentsNeedSpace: true, strings: quotes, hasVariables: true, hyphenatedWords: true
    )

    static let makefile = SyntaxRules(
        keywords: words("define else endef endif export ifdef ifeq ifndef ifneq include override unexport vpath"),
        lineComments: hash, commentsNeedSpace: true, hyphenatedWords: true, keys: .yaml
    )

    static let sql = SyntaxRules(
        keywords: words("""
            add all alter and any as asc auto_increment avg begin between bigint blob boolean by cascade case cast char
            check column commit constraint count create cross current_timestamp database date datetime decimal default
            delete desc distinct drop else end exists explain false float foreign from full function grant group having
            if in index inner insert int integer into is join key left like limit max min natural not null numeric
            offset on or order outer over partition primary procedure real references replace returning returns revoke
            right rollback row rows schema select set smallint sum table temporary text then time timestamp to
            transaction trigger true truncate union unique update using uuid values varchar view when where with
            """),
        ignoresCase: true, lineComments: [Units("--".utf16)], blockComments: cComment,
        strings: [
            StringRule("'", multiline: true, escapes: false), StringRule("\"", escapes: false),
            StringRule("`", escapes: false),
        ]
    )

    /// Comments are not part of JSON, but many tools allow them.
    static let json = SyntaxRules(
        keywords: words("true false null"), lineComments: slashes, blockComments: cComment, strings: quotes,
        keys: .json
    )

    static let yaml = SyntaxRules(
        keywords: words("true false null yes no on off True False Null"), lineComments: hash, commentsNeedSpace: true,
        strings: [StringRule("\"", multiline: true), StringRule("'", multiline: true, escapes: false)],
        stringsNeedBoundary: true, hyphenatedWords: true, keys: .yaml
    )

    static let settings = SyntaxRules(
        keywords: words("true false"), lineComments: hash + [Units(";".utf16)] + slashes, commentsNeedSpace: true,
        strings: [StringRule("\"\"\"", multiline: true), StringRule("'''", multiline: true, escapes: false)] + quotes,
        stringsNeedBoundary: true, hyphenatedWords: true, keys: .settings
    )

    static let css = SyntaxRules(
        keywords: words("important auto inherit initial none unset"), lineComments: slashes, commentsNeedSpace: true,
        blockComments: cComment, strings: quotes, attributePrefixes: Units("@#".utf16), hasVariables: true,
        hyphenatedWords: true, keys: .css
    )
}
