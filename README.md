# sml-bpe

[![CI](https://github.com/sjqtentacles/sml-bpe/actions/workflows/ci.yml/badge.svg)](https://github.com/sjqtentacles/sml-bpe/actions/workflows/ci.yml)

A byte-pair-encoding (BPE) subword tokenizer in pure Standard ML — `train`
greedily learns a sequence of merge rules from a corpus of words (at each step
merging the single most frequent adjacent symbol pair), `encode` replays those
rules against one word to produce its subword tokens, and `decode` glues tokens
back into the original string. No FFI, no external dependencies, and
**deterministic**, byte-identically under both
[MLton](http://mlton.org/) and [Poly/ML](https://www.polyml.org/).

## Status

- 51 assertions, green on MLton and Poly/ML.
- Basis library only; no vendored dependencies, builds standalone.
- Pure and deterministic across compilers: no FFI, no wall-clock, no ambient
  randomness, no threads. The same corpus always yields the same merge table,
  and every encoding is byte-identical across runs and compilers.

## Install

With [`smlpkg`](https://github.com/diku-dk/smlpkg):

```
smlpkg add github.com/sjqtentacles/sml-bpe
smlpkg sync
```

Include the MLB from your own:

```
local
  $(SML_LIB)/basis/basis.mlb
  lib/github.com/sjqtentacles/sml-bpe/... (via smlpkg)
in
  ...
end
```

This brings `structure Bpe` into scope.

## Quick start

```sml
fun repeat (w, n) = List.tabulate (n, fn _ => w)

(* a corpus is a flat word list; repeats carry their multiplicity *)
val corpus =
  List.concat
    [ repeat ("low", 5)
    , repeat ("lower", 2)
    , repeat ("newest", 6)
    , repeat ("widest", 3) ]

(* learn up to 10 merges *)
val m = Bpe.train corpus 10

(* the learned rules, in order *)
val rs = Bpe.rules m       (* [("e","s"),("es","t"),("est","</w>"),("l","o"),... *)

(* encode a word into subword tokens ("</w>" marks an end-of-word fragment) *)
val ts = Bpe.encode m "lowest"   (* ["low", "est</w>"] *)

(* decode glues tokens back, dropping the marker *)
val w = Bpe.decode ts            (* "lowest" *)

(* the induced symbol vocabulary *)
val v = Bpe.vocab m
```

## Algorithm

Classic BPE. Each word is split into single-character symbols, and a
distinguished **end-of-word marker** — the string `"</w>"` — is appended.
`train corpus k`:

1. Builds one working row per distinct corpus word, carrying that word's
   multiplicity.
2. Tallies every adjacent symbol pair across all rows, weighted by row count.
3. Merges the single most frequent pair into a new symbol `left ^ right`,
   recording the rule, and rewrites every row.
4. Repeats until `k` merges have been learned or no adjacent pair remains.

`encode m w` splits `w` into characters plus the marker and applies the merges
**in learned order**; `decode` concatenates tokens and strips the marker, so
`decode (encode m w) = w` for every `w`.

### Determinism & tie-breaking

When several pairs share the maximum frequency, the winner is the one smallest
in the **lexicographic order of the pair** `(left, right)` (compare `left`,
then `right`). This is a total order, so the learned merge table — and
therefore every encoding and the `vocab` — is byte-identical across runs,
machines, and compilers. The marker `"</w>"` begins with `'<'` (`0x3C`), which
sorts before any lowercase letter, so a pair ending in the marker ranks ahead
of one ending in a letter at equal frequency.

## API (`signature BPE`)

```sml
type merges                                    (* the learned merge table (abstract) *)

val train  : string list -> int -> merges      (* corpus words, target #merges       *)
val encode : merges -> string -> string list   (* word -> subword tokens             *)
val decode : string list -> string             (* tokens -> word (strips the marker) *)
val vocab  : merges -> string list             (* base symbols then merged symbols   *)
val rules  : merges -> (string * string) list  (* learned merges, in order           *)
```

### Conventions

- A **corpus** is a flat `string list`; a repeated word counts with its
  multiplicity. Training is independent of word order (selection is a pure
  function of the frequency tallies).
- **End-of-word marker**: the reserved string `"</w>"` is appended to every
  word internally and stripped by `decode`. A word may not itself contain the
  literal marker — that is the one input the tokenizer reserves.
- A **non-positive `k`**, an empty corpus, or a corpus with no mergeable pair
  (e.g. all empty words) yields an empty merge table. Training also **stops
  early** when no adjacent pair remains, so `rules` may be shorter than `k`.
- The **empty word** encodes to `[]`; a word with no learnable pair encodes to
  its list of characters (each followed, for the last, by a separate marker
  token).
- `vocab` lists every distinct base-alphabet symbol seen during training (in
  lexicographic order, with `"</w>"` first) followed by every merged symbol (in
  learned order), each once. Its length is bounded by `|base alphabet| +
  #merges`.

## Build & test

```
make test        # MLton
make test-poly   # Poly/ML
make all-tests   # both
make example     # build + run examples/demo.sml
make clean
```

Both compilers run the same strict-TDD suite (51 assertions) over the classic
Sennrich et al. worked-example corpus (`low`×5, `lower`×2, `newest`×6,
`widest`×3) with hand-derived expected results: the exact merge order and
frequency ranking, deterministic lexicographic tie-breaking (including
marker-vs-letter ties), early stopping and non-positive/empty `k`, symbol-by-
symbol encoding traces, encode/decode round-trips, and the `vocab` contents and
size bound.

## Example

`make example` trains on the worked-example corpus and prints the learned
merges, the induced vocabulary, and a few encodings/round-trips (byte-identical
under MLton and Poly/ML):

```
=== sml-bpe demo ==============================================

Corpus (word x count)
  low x5, lower x2, newest x6, widest x3

Learned merges (most frequent adjacent pair first)
  1. (e, s) -> es
  2. (es, t) -> est
  3. (est, </w>) -> est</w>
  4. (l, o) -> lo
  5. (lo, w) -> low
  6. (e, w) -> ew
  7. (ew, est</w>) -> ewest</w>
  8. (n, ewest</w>) -> newest</w>
  9. (low, </w>) -> low</w>
  10. (d, est</w>) -> dest</w>

Vocabulary (21 symbols)
  [</w>, d, e, i, l, n, o, r, s, t, w, es, est, est</w>, lo, low, ew, ewest</w>, newest</w>, low</w>, dest</w>]

Encoding (word -> subword tokens; "</w>" marks end of word)
  low  -> [low</w>]
  lower  -> [low, e, r, </w>]
  newest  -> [newest</w>]
  widest  -> [w, i, dest</w>]
  lowest  -> [low, est</w>]
  newer  -> [n, ew, e, r, </w>]

Decoding round-trips back to the original word
  encode then decode low  -> low
  encode then decode lower  -> lower
  encode then decode newest  -> newest
  encode then decode widest  -> widest
  encode then decode lowest  -> lowest
  encode then decode newer  -> newer

===============================================================
```

### Poly/ML note

CI builds Poly/ML 5.9.1 from source rather than using the Ubuntu package
(Poly/ML 5.7.1), whose X86 code generator can crash on some inputs. See
`.github/workflows/ci.yml`.

## License

MIT — see [LICENSE](LICENSE).
