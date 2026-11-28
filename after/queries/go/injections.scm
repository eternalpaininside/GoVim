; extends

; =========================
; SQL
; =========================

(
  (raw_string_literal
    (raw_string_literal_content) @injection.content)

  (#set! injection.language "sql")
)

; =========================
; JSON
; =========================

(
  (raw_string_literal
    (raw_string_literal_content) @injection.content)

  (#lua-match? @injection.content "^%s*{")

  (#set! injection.language "json")
)

(
  (raw_string_literal
    (raw_string_literal_content) @injection.content)

  (#lua-match? @injection.content "^%s*%[")

  (#set! injection.language "json")
)

; =========================
; Regular expressions
; =========================

(
  (call_expression
    function: (selector_expression
      operand: (identifier) @_package
      field: (field_identifier) @_method)
    arguments: (argument_list
      .
      (raw_string_literal
        (raw_string_literal_content) @injection.content)))

  (#eq? @_package "regexp")

  (#any-of? @_method
    "Compile"
    "MustCompile"
    "CompilePOSIX"
    "MustCompilePOSIX"
    "Match"
    "MatchString"
    "MatchReader")

  (#set! injection.language "regex")
)
