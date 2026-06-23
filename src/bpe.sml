(* bpe.sml

   Implementation of `BPE` as a pure, opaque `Bpe` structure.

   Everything is Basis-library `int`/`string`/`list` values threaded through
   pure helpers, so results are deterministic and identical under MLton and
   Poly/ML. There is no FFI, no wall-clock, no randomness, and no mutable
   state. We deliberately avoid `ListMergeSort` (not in the default MLton MLB)
   and use a small Basis-only insertion sort instead.

   Representation
   --------------
   A "symbol" is a `string`; a tokenized word is a `string list` of symbols.
   Each raw word is exploded into single-character symbols with the end-of-word
   marker `marker` appended. `merges` records, in learned order, the list of
   merge rules (each a `(left, right)` symbol pair) together with the sorted
   base alphabet observed during training, so `vocab` can be derived without
   re-reading the corpus.

   Training threads a working multiset of `(symbols, count)` rows -- one row per
   distinct corpus word, carrying its multiplicity -- through repeated rounds.
   Each round tallies adjacent-pair frequencies (weighted by row count) into an
   association list, selects the winner (max frequency, ties broken by the
   lexicographic order of the pair), and rewrites every row by fusing that
   pair. The loop stops after `k` rounds or as soon as no adjacent pair remains
   (every row is a single symbol), whichever comes first. *)

structure Bpe :> BPE =
struct
  (* The reserved end-of-word marker symbol. *)
  val marker = "</w>"

  type merges =
    { rules : (string * string) list   (* learned, in order              *)
    , base  : string list }            (* sorted distinct base symbols   *)

  (* ---- small Basis-only helpers ------------------------------------- *)

  (* Total order on symbol pairs: compare left, then right. *)
  fun pairLess ((a1, b1), (a2, b2)) =
    case String.compare (a1, a2) of
        LESS => true
      | GREATER => false
      | EQUAL => String.compare (b1, b2) = LESS

  (* Insertion sort (stable, Basis-only) over a list given a `<` predicate. *)
  fun insSort less xs =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            if less (y, x) then y :: insert (x, ys) else x :: y :: ys
    in
      List.foldr insert [] xs
    end

  fun stringLess (a, b) = String.compare (a, b) = LESS

  (* Membership / distinct for small string lists. *)
  fun member (x, xs) = List.exists (fn y => y = x) xs
  fun addDistinct (x, xs) = if member (x, xs) then xs else x :: xs

  (* ---- corpus -> initial symbol rows -------------------------------- *)

  (* Explode a raw word into single-character symbols plus the marker. The
     empty word becomes just [marker] internally; callers special-case it. *)
  fun symbolsOf w =
    List.map Char.toString (String.explode w) @ [marker]

  (* Group equal words, accumulating their multiplicities, preserving nothing
     about order (training is order-independent because selection is a pure
     function of the frequency tallies). Returns (symbols, count) rows. *)
  fun countRows words =
    let
      (* assoc on the raw word string *)
      fun bump (w, acc) =
        let
          fun go [] = [(w, 1)]
            | go ((w', n) :: rest) =
                if w' = w then (w', n + 1) :: rest else (w', n) :: go rest
        in
          go acc
        end
      val counted = List.foldl bump [] words
    in
      List.map (fn (w, n) => (symbolsOf w, n)) counted
    end

  (* Distinct base symbols (single chars + marker) across the corpus, sorted. *)
  fun baseAlphabet words =
    let
      val syms =
        List.foldl
          (fn (w, acc) =>
             List.foldl addDistinct acc (symbolsOf w))
          [] words
    in
      insSort stringLess syms
    end

  (* ---- pair tallies and merging ------------------------------------- *)

  (* Add `n` to the count of `pair` in the association list `acc`. *)
  fun bumpPair (pair, n, acc) =
    let
      fun go [] = [(pair, n)]
        | go ((p, c) :: rest) =
            if p = pair then (p, c + n) :: rest else (p, c) :: go rest
    in
      go acc
    end

  (* Tally adjacent pairs across all rows, weighting by row count. *)
  fun tally rows =
    let
      fun rowPairs ((syms, n), acc) =
        let
          fun go (a :: (rest as b :: _), acc) =
                go (rest, bumpPair ((a, b), n, acc))
            | go (_, acc) = acc
        in
          go (syms, acc)
        end
    in
      List.foldl rowPairs [] rows
    end

  (* Pick the winning pair: maximum count, ties broken by `pairLess`. Returns
     NONE when there is no pair at all. *)
  fun bestPair tallies =
    let
      fun better ((p, c), (bp, bc)) =
        c > bc orelse (c = bc andalso pairLess (p, bp))
      fun go ([], best) = best
        | go ((cand) :: rest, NONE) = go (rest, SOME cand)
        | go ((cand) :: rest, SOME best) =
            go (rest, SOME (if better (cand, best) then cand else best))
    in
      case go (tallies, NONE) of
          NONE => NONE
        | SOME (p, _) => SOME p
    end

  (* Fuse every adjacent occurrence of `(a,b)` in one symbol list into `a^b`. *)
  fun fuse (a, b) syms =
    let
      fun go (x :: y :: rest) =
            if x = a andalso y = b then (a ^ b) :: go rest
            else x :: go (y :: rest)
        | go other = other
    in
      go syms
    end

  fun fuseRows pair rows =
    List.map (fn (syms, n) => (fuse pair syms, n)) rows

  (* ---- training ----------------------------------------------------- *)

  fun train words k =
    let
      val base = baseAlphabet words
      fun loop (_, rows, acc) =
            (* acc holds rules in reverse learned order *)
            if k <= List.length acc then List.rev acc
            else
              (case bestPair (tally rows) of
                   NONE => List.rev acc
                 | SOME pair =>
                     loop (k, fuseRows pair rows, pair :: acc))
      val rules = if k <= 0 then [] else loop (k, countRows words, [])
    in
      { rules = rules, base = base }
    end

  (* ---- encoding / decoding ------------------------------------------ *)

  fun encode ({rules, ...} : merges) w =
    if w = "" then []
    else
      let
        val init = symbolsOf w
        val merged = List.foldl (fn (pair, syms) => fuse pair syms) init rules
      in
        merged
      end

  (* Replace every occurrence of `marker` in `s` with "" via a left-to-right
     scan over a substring view. The marker only ever appears at a word's end,
     and words may not contain the literal marker, so this is exact. *)
  fun stripMarkers s =
    let
      val mlen = String.size marker
      fun go (ss, acc) =
        if Substring.size ss < mlen then
          acc ^ Substring.string ss
        else if Substring.isPrefix marker ss then
          go (Substring.slice (ss, mlen, NONE), acc)
        else
          let val c = Substring.sub (ss, 0)
          in go (Substring.slice (ss, 1, NONE), acc ^ String.str c) end
    in
      go (Substring.full s, "")
    end

  (* Concatenate tokens back into the original word, dropping the marker. *)
  fun decode tokens = stripMarkers (String.concat tokens)

  (* ---- vocabulary --------------------------------------------------- *)

  fun rules ({rules = rs, ...} : merges) = rs

  fun vocab ({rules = rs, base} : merges) =
    base @ List.map (fn (a, b) => a ^ b) rs
end
