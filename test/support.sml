(* support.sml -- shared helpers and fixed corpora for the sml-bpe tests.

   BPE answers are exact symbol lists and integer counts, so comparisons use
   the harness's structural `checkStringList`/`checkInt` rather than any
   epsilon: there is no floating point anywhere in this library. The helpers
   here build the toy corpora the suites reuse and stringify merge rules so
   failures print readably. *)

structure Support =
struct
  structure B = Bpe

  (* The canonical Sennrich et al. BPE worked example, as a flat word list with
     each word repeated according to its corpus count:
       low x5, lower x2, newest x6, widest x3.
     Hand-deriving adjacent-pair frequencies over this corpus (with the "</w>"
     end-of-word marker) gives a fully determined merge order, which the train
     suite checks merge-by-merge. *)
  fun repeat (w, n) = List.tabulate (n, fn _ => w)
  val toyCorpus =
    List.concat
      [ repeat ("low", 5)
      , repeat ("lower", 2)
      , repeat ("newest", 6)
      , repeat ("widest", 3) ]

  (* Render a merge rule as "left+right" for diagnostics / list comparisons. *)
  fun ruleStr (a, b) = a ^ "+" ^ b
  fun ruleStrs rs = List.map ruleStr rs
end
