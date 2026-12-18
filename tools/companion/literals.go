package main

// Only data literals from WoW's serializer and our generated price exports.
// There is no Lua interpreter, expression evaluation or general file loader.
import (
	"bytes"
	"errors"
	"fmt"
	"math"
	"strconv"
	"strings"
)

type table map[any]any
type literals struct {
	s string
	i int
}

func (p *literals) skip() {
	for p.i < len(p.s) {
		switch p.s[p.i] {
		case ' ', '\t', '\n', '\r':
			p.i++
		case '-':
			if !strings.HasPrefix(p.s[p.i:], "--") {
				return
			}
			for p.i < len(p.s) && p.s[p.i] != '\n' && p.s[p.i] != '\r' {
				p.i++
			}
		default:
			return
		}
	}
}
func (p *literals) take(s string) bool {
	p.skip()
	if !strings.HasPrefix(p.s[p.i:], s) {
		return false
	}
	p.i += len(s)
	return true
}
func (p *literals) quoted() (string, error) {
	var b strings.Builder
	for p.i < len(p.s) {
		c := p.s[p.i]
		p.i++
		if c == '"' {
			return b.String(), nil
		}
		if c == '\n' || c == '\r' {
			break
		}
		if c == '\\' {
			if p.i == len(p.s) {
				break
			}
			c = p.s[p.i]
			p.i++
			switch c {
			case '"', '\\', '\'', '\n':
			case 'a':
				c = '\a'
			case 'b':
				c = '\b'
			case 'f':
				c = '\f'
			case 'n':
				c = '\n'
			case 'r':
				c = '\r'
			case 't':
				c = '\t'
			case 'v':
				c = '\v'
			default:
				if c < '0' || c > '9' {
					return "", errors.New("unsupported escape")
				}
				n := int(c - '0')
				for k := 1; k < 3 && p.i < len(p.s) && p.s[p.i] >= '0' && p.s[p.i] <= '9'; k++ {
					n = n*10 + int(p.s[p.i]-'0')
					p.i++
				}
				if n > 255 {
					return "", errors.New("invalid byte escape")
				}
				c = byte(n)
			}
		}
		b.WriteByte(c)
	}
	return "", errors.New("unfinished string")
}

func (p *literals) value(depth int) (any, error) {
	if depth > 64 {
		return nil, errors.New("excessive nesting")
	}
	if p.take("{") {
		t := table{}
		idx := 0
		for !p.take("}") {
			var key any
			if p.take("[") {
				k, err := p.value(depth + 1)
				if err != nil || !p.take("]") || !p.take("=") {
					return nil, errors.New("invalid key")
				}
				switch k.(type) {
				case string, float64:
					key = k
				default:
					return nil, errors.New("unsupported key")
				}
			} else {
				start := p.i
				for p.i < len(p.s) && strings.ContainsRune("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_", rune(p.s[p.i])) {
					p.i++
				}
				name := p.s[start:p.i]
				if name != "" && p.take("=") {
					key = name
				} else {
					p.i = start
					idx++
					key = float64(idx)
				}
			}
			if _, exists := t[key]; exists {
				return nil, fmt.Errorf("duplicate key %v", key)
			}
			v, err := p.value(depth + 1)
			if err != nil {
				return nil, err
			}
			if v != nil {
				t[key] = v
			}
			if !p.take(",") && !p.take(";") {
				if p.take("}") {
					break
				}
				return nil, errors.New("expected table separator")
			}
		}
		return t, nil
	}
	if p.take("\"") {
		return p.quoted()
	}
	if p.take("true") {
		return true, nil
	}
	if p.take("false") {
		return false, nil
	}
	if p.take("nil") {
		return nil, nil
	}
	start := p.i
	for p.i < len(p.s) && strings.ContainsRune("-+.0123456789eE", rune(p.s[p.i])) {
		p.i++
	}
	n, err := strconv.ParseFloat(p.s[start:p.i], 64)
	if err != nil || math.IsInf(n, 0) || math.IsNaN(n) {
		return nil, errors.New("expected a data literal")
	}
	return n, nil
}

func parse(data []byte, name string) (table, error) {
	p := literals{s: strings.TrimPrefix(string(data), "\uFEFF")}
	if !p.take(name) || !p.take("=") {
		return nil, fmt.Errorf("expected %s assignment", name)
	}
	v, err := p.value(0)
	if err != nil {
		return nil, fmt.Errorf("byte %d: %w", p.i, err)
	}
	p.take(";")
	p.skip()
	if p.i != len(p.s) {
		return nil, fmt.Errorf("unexpected content at byte %d", p.i)
	}
	t, ok := v.(table)
	if !ok {
		return nil, errors.New("expected a table")
	}
	return t, nil
}

// Re-encode validated values only. Never copy input comments or executable text.
func writeValue(b *bytes.Buffer, v any) {
	switch x := v.(type) {
	case table:
		b.WriteString("{\n")
		for k, val := range x {
			b.WriteByte('[')
			writeValue(b, k)
			b.WriteString("]=")
			writeValue(b, val)
			b.WriteString(",\n")
		}
		b.WriteByte('}')
	case string:
		b.WriteByte('"')
		for i := 0; i < len(x); i++ {
			c := x[i]
			if c < 32 {
				fmt.Fprintf(b, "\\%03d", c)
				continue
			}
			if c == '"' || c == '\\' {
				b.WriteByte('\\')
			}
			b.WriteByte(c)
		}
		b.WriteByte('"')
	case float64:
		b.WriteString(strconv.FormatFloat(x, 'g', -1, 64))
	case bool:
		b.WriteString(strconv.FormatBool(x))
	}
}
