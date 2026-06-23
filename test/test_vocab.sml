(* test_vocab.sml -- the induced symbol vocabulary and its size bound.

   `vocab` lists every distinct base-alphabet symbol seen during training (in
   lexicographic order), followed by every merged symbol (in learned order).
   Its size is therefore bounded by |base alphabet| + (number of merges). The
   end-of-word marker counts as a base symbol because it is part of every
   word's initial symbol sequence. *)

structure VocabTests =
struct
  open Support
  structure B = Bpe

  fun run () =
    let
      (* Toy corpus base alphabet: the distinct characters across
         low/lower/newest/widest = d,e,i,l,n,o,r,s,t,w  (10 letters) plus the
         "</w>" marker = 11 base symbols. *)
      val baseCount = 11

      val () = Harness.section "base vocabulary (0 merges)"
      val m0 = B.train toyCorpus 0
      val () = Harness.checkInt "no merges -> just the base symbols"
                 (baseCount, List.length (B.vocab m0))
      (* Base symbols come first, lexicographically. "</w>" sorts before all
         lowercase letters ('<' = 0x3C < 'a' = 0x61). *)
      val () = Harness.checkStringList "base symbols in lexicographic order"
                 ( ["</w>", "d", "e", "i", "l", "n", "o", "r", "s", "t", "w"]
                 , B.vocab m0 )

      val () = Harness.section "merges extend the vocabulary in learned order"
      val m5 = B.train toyCorpus 5
      val () = Harness.checkStringList "5 merges append 5 merged symbols"
                 ( ["</w>", "d", "e", "i", "l", "n", "o", "r", "s", "t", "w",
                    "es", "est", "est</w>", "lo", "low"]
                 , B.vocab m5 )
      val () = Harness.checkInt "vocab size = base + merges"
                 (baseCount + 5, List.length (B.vocab m5))

      val () = Harness.section "vocab size is bounded by base + #merges"
      val ks = [0, 1, 2, 3, 4, 5, 50, 500]
      val () =
        List.app
          (fn k =>
             let val m = B.train toyCorpus k
                 val nMerges = List.length (B.rules m)
             in Harness.check
                  ("vocab(k=" ^ Int.toString k ^ ") <= base + #merges")
                  (List.length (B.vocab m) <= baseCount + nMerges)
             end)
          ks

      val () = Harness.section "vocab entries are distinct"
      val v = B.vocab m5
      val noDup = List.length v
                  = List.length
                      (List.foldr
                         (fn (x, acc) =>
                            if List.exists (fn y => y = x) acc then acc
                            else x :: acc)
                         [] v)
      val () = Harness.check "no duplicate vocab symbols" noDup
    in
      ()
    end
end
