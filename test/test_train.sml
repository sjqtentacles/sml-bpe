(* test_train.sml -- merge learning order, frequency ranking, deterministic
   lexicographic tie-breaking, and stopping conditions.

   Corpus (see Support): low x5, lower x2, newest x6, widest x3.
   With the "</w>" end-of-word marker, the hand-derived merge order is:

     1. (e,s)          -- es,st,t</w> all tie at freq 9; "e" < "s" < "t"
     2. (es,t)         -- est and t</w> tie at 9; "es" < "t"
     3. (est,</w>)     -- freq 9, sole leader
     4. (l,o)          -- lo and ow tie at 7; "l" < "o"
     5. (lo,w)         -- freq 7, sole leader *)

structure TrainTests =
struct
  open Support
  structure B = Bpe

  fun run () =
    let
      val () = Harness.section "merge order on the toy corpus"
      val m5 = B.train toyCorpus 5
      val () = Harness.checkStringList "first five merges in frequency order"
                 ( ["e+s", "es+t", "est+</w>", "l+o", "lo+w"]
                 , ruleStrs (B.rules m5) )

      val () = Harness.section "prefixes are stable as k grows"
      val m1 = B.train toyCorpus 1
      val m2 = B.train toyCorpus 2
      val m3 = B.train toyCorpus 3
      val () = Harness.checkStringList "k=1 learns just (e,s)"
                 (["e+s"], ruleStrs (B.rules m1))
      val () = Harness.checkStringList "k=2 learns (e,s),(es,t)"
                 (["e+s", "es+t"], ruleStrs (B.rules m2))
      val () = Harness.checkStringList "k=3 adds (est,</w>)"
                 (["e+s", "es+t", "est+</w>"], ruleStrs (B.rules m3))

      val () = Harness.section "tie-breaking is lexicographic by pair"
      (* Two equally frequent pairs, (a,b) and (a,c): "b" < "c" must win. Each
         word occurs once; pairs (a,b) and (a,c) each appear twice. *)
      val tie = ["ab", "ab", "ac", "ac"]
      val tm = B.train tie 1
      val () = Harness.checkStringList "(a,b) beats (a,c) at equal frequency"
                 (["a+b"], ruleStrs (B.rules tm))
      (* Same left rank, differing only by the marker: a real letter beats the
         marker because "x" ... actually compare second element vs "</w>".
         "</w>" begins with '<' (0x3C) which is below any lowercase letter, so
         a pair ending in the marker sorts *before* one ending in a letter. *)
      val tie2 = ["xy", "xy", "x", "x"]   (* (x,y) twice; (x,</w>) ... *)
      (* word "x" -> x </w> ; (x,</w>) freq 2. word "xy" -> x y </w>;
         (x,y) freq 2, (y,</w>) freq 2. Leaders at 2: (x,y),(x,</w>),(y,</w>).
         Lexicographically: compare ("x","</w>") vs ("x","y") vs ("y","</w>").
         ("x","</w>") < ("x","y") since "</w>" < "y"; and "x" < "y". So winner
         is (x,</w>). *)
      val tm2 = B.train tie2 1
      val () = Harness.checkStringList "marker pair sorts before letter pair"
                 (["x+</w>"], ruleStrs (B.rules tm2))

      val () = Harness.section "stopping conditions"
      (* Requesting more merges than the corpus can supply stops early: the toy
         corpus runs out of pairs occurring (it bottoms out), so rules() is
         shorter than the huge k. *)
      val mBig = B.train toyCorpus 1000
      val () = Harness.check "k=1000 stops well short of 1000 merges"
                 (List.length (B.rules mBig) < 1000)
      val () = Harness.check "k=1000 keeps the known prefix"
                 (List.take (ruleStrs (B.rules mBig), 5)
                    = ["e+s", "es+t", "est+</w>", "l+o", "lo+w"])

      (* Non-positive k learns nothing. *)
      val () = Harness.checkInt "k=0 learns no merges"
                 (0, List.length (B.rules (B.train toyCorpus 0)))
      val () = Harness.checkInt "negative k learns no merges"
                 (0, List.length (B.rules (B.train toyCorpus ~3)))

      (* An empty corpus, or single-character words, have no mergeable pair... *)
      val () = Harness.checkInt "empty corpus -> 0 merges"
                 (0, List.length (B.rules (B.train [] 10)))
      (* ...but single-char words still pair the char with the marker, so they
         DO have a learnable pair. Use truly pairless input: empty strings. *)
      val () = Harness.checkInt "all-empty-words corpus -> 0 merges"
                 (0, List.length (B.rules (B.train ["", "", ""] 10)))

      (* A single distinct one-letter word: "a" -> a </w>; one pair (a,</w>). *)
      val mA = B.train ["a", "a"] 5
      val () = Harness.checkStringList "single letter merges char with marker"
                 (["a+</w>"], ruleStrs (B.rules mA))
    in
      ()
    end
end
