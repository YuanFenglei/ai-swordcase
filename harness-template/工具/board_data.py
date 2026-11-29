"""Read the project's data-only window.BOARD_DATA assignment without executing JS."""
import json
import re


_GAP = re.compile(r"(?:[\s\ufeff]+|/\*.*?\*/|//[^\r\n]*)*", re.S)
_KEY = re.compile(r"[A-Za-z_$][A-Za-z0-9_$]*")
_DECODER = json.JSONDecoder()


def parse_board_text(text, spans=None):
    """Parse JSON values with unquoted keys, comments and trailing commas.

    Optional spans map paths such as ('features', 2, 'counts', 'done') to their
    source offsets, allowing a sync to preserve formatting and unrelated fields.
    """
    pos = _GAP.match(text).end()

    def consume(symbol):
        nonlocal pos
        if text.startswith(symbol, pos):
            pos = _GAP.match(text, pos + len(symbol)).end()
            return True
        return False

    def require(symbol):
        if not consume(symbol):
            raise ValueError("expected %r at offset %d" % (symbol, pos))

    def value(path):
        nonlocal pos
        start = pos
        ch = text[pos:pos + 1]
        if ch in ("{", "["):
            is_object = ch == "{"
            result = {} if is_object else []
            close = "}" if is_object else "]"
            consume(ch)
            while not text.startswith(close, pos):
                if is_object:
                    key_match = _KEY.match(text, pos)
                    if key_match:
                        key, pos = key_match.group(), key_match.end()
                    else:
                        key, pos = _DECODER.raw_decode(text, pos)
                        if not isinstance(key, str):
                            raise ValueError("object key must be a string at offset %d" % pos)
                    pos = _GAP.match(text, pos).end()
                    require(":")
                    result[key] = value(path + (key,))
                else:
                    result.append(value(path + (len(result),)))
                if not consume(","):
                    break
            if not text.startswith(close, pos):
                raise ValueError("expected %r at offset %d" % (close, pos))
            pos += 1
        else:
            result, pos = _DECODER.raw_decode(text, pos)
        if spans is not None:
            spans[path] = (start, pos)
        pos = _GAP.match(text, pos).end()
        return result

    for symbol in ("window", ".", "BOARD_DATA", "="):
        require(symbol)
    board = value(())
    consume(";")
    if pos != len(text):
        raise ValueError("unexpected content at offset %d" % pos)
    return board

