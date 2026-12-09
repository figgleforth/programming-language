package dotcode

import "core:slice"
import "core:unicode"
import "core:unicode/utf8"
import "core:mem"
import "core:fmt"

Lexer_Error :: enum {
    None,
    Unexpected_Rune, // A rune is one UTF-8 character
}

Lexeme_Type :: enum {
    Identifier,
    Operator,
    Literal,
    Whitespace,
    Delimiter,
}

Literal_Type :: enum {
    String,
    Symbol,
    Number,
    Fence,
    Comment,
}

Lexeme :: struct {
    text: string, // note; Keep it as string not []rune. Zero-allocation slice into lexer.input
    file: string,
    type: Lexeme_Type,
    reserved: bool,
    start_line, end_line: i32,
    start_column, end_column: i32,
}

Lexer :: struct {
    index: int, // note; Using int to match len() and slice indexing natively
    column: i32,
    line: i32,
    file: string,
    input: string,
    lexemes: [dynamic]Lexeme,
    allocator: mem.Allocator, // Arena allocator to share with the Parser
}

init_lexer :: proc(input: string, file := "", allocator := context.allocator) -> Lexer {
    return Lexer {
        index = 0,
        column = 1,
        line = 1,
        file = file,
        input = input,
        allocator = allocator,
        lexemes = make([dynamic]Lexeme, allocator)
    }
}

eat :: proc(lexer: ^Lexer, expected: rune = 0) -> (eaten: rune, wanted: rune, error: Lexer_Error) {
    curr, width := current(lexer)
    if expected > 0 && expected != curr do return expected, curr, .Unexpected_Rune

    eaten = curr
    lexer.index += 1
    if eaten == '\n' || (eaten == '\r' && peek(lexer, 0) != "\n") {
        lexer.line += 1
        lexer.column = 1
    } else {
        lexer.column += 1
    }

    return eaten, expected, nil
}

mark_source_start :: proc(lexer: ^Lexer, lexeme: ^Lexeme) {
    lexeme.start_line = lexer.line
    lexeme.start_column = lexer.column
}

mark_source_end :: proc(lexer: ^Lexer, lexeme: ^Lexeme) {
    lexeme.end_line = lexer.line
    lexeme.end_column = max(1, lexer.column - 1)
}

remaining :: proc(lexer: ^Lexer) -> bool {
    return lexer.index < len(lexer.input)
}

remainder :: proc(lexer: ^Lexer) -> string {
    return lexer.input[lexer.index:]
}

current :: proc(lexer: ^Lexer) -> (it: rune, width: int) {
    if !remaining(lexer) do return 0, 0
    return utf8.decode_rune_in_string(lexer.input[lexer.index:])
}

current_as_string :: proc(lexer: ^Lexer) -> string {
    _, width := current(lexer)
    return lexer.input[lexer.index:][:width]
}

previous :: proc(lexer: ^Lexer) -> rune {
    if lexer.index <= 0 do return 0 // note; 0 is the default value for a rune
    it, _ := utf8.decode_last_rune_in_string(lexer.input[:lexer.index])
    return it
}

peek :: proc(lexer: ^Lexer, offset_from_curr := 1, length := 1) -> string {
    start := min(lexer.index + offset_from_curr, len(lexer.input))
    end   := min(start + length, len(lexer.input))
    return lexer.input[start:end]
}

is_delimiter :: proc(it: rune) -> bool {
    DELIMITERS :: []rune {',', ';', '{', '}', '(', ')', '[', ']', '\n', '\r'}
    return slice.contains(DELIMITERS, it)
}

is_identifier :: proc(it: rune) -> bool {
    return unicode.is_alpha(it) || it == '_'
}

lex_number :: proc(lexer: ^Lexer) -> (Lexeme, Lexer_Error) {
    return Lexeme{}, .None
}

output :: proc(lexer: ^Lexer) -> (Lexeme, Lexer_Error) {
    for remaining(lexer) {
        curr, _ := current(lexer)

        // temporary. turns a rune into a string
        s := current_as_string(lexer)
        eat(lexer)
        fmt.printfln("output: %q", s)
        // temporary

        if is_delimiter(curr) {
            // note; \n is a delimiter and unicode.is_white_space('\n') returns true, so here, is_delimiter runs before is_white_space unlike in my Ruby version. Otherwise is_delimiter('\n') would never catch.
        } else if unicode.is_white_space(curr) {
        } else if is_identifier(curr) {
        } else {
        }

    }

    return Lexeme{}, .None
}

main :: proc() {
    l := init_lexer("a b\nc")
    output(&l)
}
