(* demo.sml

   A tour of `sml-bpe`: trains a byte-pair-encoding tokenizer on the classic
   worked-example corpus, prints the merges it learns (in order), then shows how
   a handful of words encode into subword tokens and decode back. The output is
   fully deterministic and byte-identical across MLton and Poly/ML -- no clocks,
   no randomness.

   Build and run with `make example`. *)

structure B = Bpe

fun line s = print (s ^ "\n")
fun repeat (w, n) = List.tabulate (n, fn _ => w)

(* low x5, lower x2, newest x6, widest x3 (Sennrich et al. worked example). *)
val corpus =
  List.concat
    [ repeat ("low", 5)
    , repeat ("lower", 2)
    , repeat ("newest", 6)
    , repeat ("widest", 3) ]

val merges = B.train corpus 10

fun toks ts = "[" ^ String.concatWith ", " ts ^ "]"
fun ruleLine i (a, b) =
  line ("  " ^ Int.toString i ^ ". (" ^ a ^ ", " ^ b ^ ") -> " ^ a ^ b)

val () = line "=== sml-bpe demo =============================================="
val () = line ""
val () = line "Corpus (word x count)"
val () = line "  low x5, lower x2, newest x6, widest x3"
val () = line ""

val () = line "Learned merges (most frequent adjacent pair first)"
val () =
  ignore (List.foldl (fn (r, i) => (ruleLine i r; i + 1)) 1 (B.rules merges))
val () = line ""

val () = line ("Vocabulary (" ^ Int.toString (List.length (B.vocab merges))
               ^ " symbols)")
val () = line ("  " ^ toks (B.vocab merges))
val () = line ""

val () = line "Encoding (word -> subword tokens; \"</w>\" marks end of word)"
val words = ["low", "lower", "newest", "widest", "lowest", "newer"]
val () =
  List.app
    (fn w =>
       line ("  " ^ w ^ "  -> " ^ toks (B.encode merges w)))
    words
val () = line ""

val () = line "Decoding round-trips back to the original word"
val () =
  List.app
    (fn w =>
       line ("  encode then decode " ^ w ^ "  -> "
             ^ B.decode (B.encode merges w)))
    words
val () = line ""
val () = line "==============================================================="
