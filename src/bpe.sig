(* bpe.sig

   A byte-pair-encoding (BPE) subword tokenizer in pure Standard ML. Given a
   corpus of words, `train` greedily learns a sequence of merge rules: at each
   step it counts every adjacent symbol pair across the corpus (weighted by how
   often each word occurs) and merges the single most frequent pair into a new
   symbol, recording the rule. `encode` replays those rules, in the order they
   were learned, against one word to produce its subword tokens; `decode` glues
   tokens back into the original string.

   End-of-word marker
   ------------------
   Each word is split into its single-character symbols and then a distinguished
   end-of-word marker symbol -- the string "</w>" -- is appended. The marker
   lets the learner and encoder distinguish a fragment that ends a word from the
   same fragment in the middle of a word, exactly as in the classic BPE recipe.
   The marker is internal: `decode` strips it, so encode-then-decode always
   round-trips back to the original word. A word may not itself contain the
   literal marker string; that is the one input the tokenizer reserves.

   Determinism
   -----------
   Everything is built on Basis-library `int`/`string`/`list` values threaded
   through pure helpers. Pair-frequency ties are broken by the lexicographic
   order of the pair `(left, right)` (comparing `left` first, then `right`),
   which is a total order, so the learned merge table -- and therefore every
   encoding -- is byte-identical across runs, machines, and compilers (MLton and
   Poly/ML). There is no FFI, no wall-clock, no ambient randomness, and no
   threads. *)

signature BPE =
sig
  (* The learned merge table (abstract). Build it with `train`. *)
  type merges

  (* `train corpus k` learns at most `k` merges from `corpus` (a list of words;
     repeated words count with their multiplicity). It repeatedly merges the
     most frequent adjacent symbol pair -- ties broken by the lexicographic
     order of the pair -- stopping after `k` merges or when no pair occurs more
     than once is left to merge (whichever comes first). A non-positive `k`, or
     a corpus with no mergeable pair, yields an empty merge table. *)
  val train : string list -> int -> merges

  (* `encode m w` splits `w` into single-character symbols plus the end-of-word
     marker, then applies the merges in `m` in learned order, returning the
     resulting subword tokens (with the marker stripped from the final token).
     The empty word encodes to `[]`; a word with no learnable pair encodes to
     its list of characters. *)
  val encode : merges -> string -> string list

  (* `decode ts` concatenates the tokens `ts` back into a single string,
     dropping any end-of-word marker. `decode (encode m w) = w` for every `w`. *)
  val decode : string list -> string

  (* `vocab m` is the symbol vocabulary the merges induce: every base-alphabet
     symbol seen during training followed by every merged symbol, each listed
     once, in a deterministic order (base symbols in lexicographic order, then
     merged symbols in the order they were learned). Its length is bounded by
     the number of distinct base symbols plus the number of merges. *)
  val vocab : merges -> string list

  (* The ordered list of learned merge rules as `(left, right)` symbol pairs,
     in the order they were learned. Length is at most the `k` passed to
     `train`. *)
  val rules : merges -> (string * string) list
end
