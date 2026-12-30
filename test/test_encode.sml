(* test_encode.sml -- applying learned merges to words, and the
   encode/decode round-trip.

   Using the toy corpus's five learned merges
     (e,s) (es,t) (est,</w>) (l,o) (lo,w)
   we can hand-trace encodings symbol by symbol. The end-of-word marker is
   internal: it is appended before merging and stripped by `decode`, so the
   tokens of a word reflect the marker (e.g. "est</w>") but the round-trip
   always returns the bare word. *)

structure EncodeTests =
struct
  open Support
  structure B = Bpe

  fun run () =
    let
      val m = B.train toyCorpus 5   (* (e,s)(es,t)(est,</w>)(l,o)(lo,w) *)

      val () = Harness.section "encoding traces the learned merges"
      (* "newest" -> n e w e s t </w>
         (e,s):     n e w es t </w>
         (es,t):    n e w est </w>
         (est,</w>):n e w est</w>
         (l,o)/(lo,w): no l/o here.  tokens: n,e,w,est</w> -> "est</w>" stays *)
      val () = Harness.checkStringList "encode newest"
                 (["n", "e", "w", "est</w>"], B.encode m "newest")
      (* "widest" -> w i d e s t </w> -> ... -> w i d est</w> *)
      val () = Harness.checkStringList "encode widest"
                 (["w", "i", "d", "est</w>"], B.encode m "widest")
      (* "low" -> l o w </w> ; (l,o): lo w </w> ; (lo,w): low </w>.  No merge
         joins the marker here, so it stays a separate token "</w>"... but
         decode drops it. Tokens carry the marker token literally. *)
      val () = Harness.checkStringList "encode low"
                 (["low", "</w>"], B.encode m "low")
      (* "lower" -> l o w e r </w> ; (l,o): lo w e r </w> ; (lo,w): low e r </w> *)
      val () = Harness.checkStringList "encode lower"
                 (["low", "e", "r", "</w>"], B.encode m "lower")

      val () = Harness.section "a word with no learnable pair encodes to chars"
      (* "z" never appeared; "zz" splits to z z </w>, no merge applies, so the
         tokens are the characters plus the trailing marker token. *)
      val () = Harness.checkStringList "encode zz (no applicable merge)"
                 (["z", "z", "</w>"], B.encode m "zz")
      (* With an empty merge table every word is its characters + marker. *)
      val m0 = B.train toyCorpus 0
      val () = Harness.checkStringList "empty merges -> chars of newest"
                 (["n", "e", "w", "e", "s", "t", "</w>"], B.encode m0 "newest")

      val () = Harness.section "edge-case words"
      val () = Harness.checkStringList "empty word encodes to []"
                 ([], B.encode m "")
      (* single character: "a" -> a </w>, no learned merge touches it. *)
      val () = Harness.checkStringList "single char a"
                 (["a", "</w>"], B.encode m "a")

      val () = Harness.section "decode concatenates and strips the marker"
      val () = Harness.checkString "decode of newest tokens"
                 ("newest", B.decode (B.encode m "newest"))
      val () = Harness.checkString "decode low"
                 ("low", B.decode (B.encode m "low"))
      val () = Harness.checkString "decode of bare tokens (no marker)"
                 ("abc", B.decode ["a", "bc"])
      val () = Harness.checkString "decode of empty token list"
                 ("", B.decode [])
      val () = Harness.checkString "decode tolerates a lone marker token"
                 ("", B.decode ["</w>"])

      val () = Harness.section "encode then decode round-trips every word"
      val words = ["low", "lower", "newest", "widest", "lowest",
                   "wide", "new", "owl", "well", "a", "zzz", ""]
      val () =
        List.app
          (fn w =>
             Harness.checkString ("round-trip " ^ (if w = "" then "<empty>" else w))
               (w, B.decode (B.encode m w)))
          words

      val () = Harness.section "every byte round-trips"
      fun roundTrips m w = B.decode (B.encode m w) = w
      val () = Harness.check "all 256 single-byte words"
                 (List.all (roundTrips m)
                    (List.tabulate (256, fn n => String.str (Char.chr n))))
      val () = Harness.checkStringList "quote and backslash are single symbols"
                 (["a", "\"", "\\", "</w>"], B.encode m "a\"\\")
      (* U+00E9 is the two bytes 195, 169; training merges them. *)
      val utf8 = "caf\195\169"
      val mu = B.train [utf8, utf8, "\195\169t\195\169"] 3
      val () = Harness.check "UTF-8 word, no merges" (roundTrips m0 utf8)
      val () = Harness.check "UTF-8 word, trained" (roundTrips mu utf8)
      val () = Harness.check "UTF-8 bytes merge first"
                 (case B.rules mu of
                    (l, r) :: _ => l = "\195" andalso r = "\169"
                  | [] => false)
      val () = Harness.check "vocab holds raw bytes"
                 (List.exists (fn s => s = "\195\169") (B.vocab mu))
    in
      ()
    end
end
