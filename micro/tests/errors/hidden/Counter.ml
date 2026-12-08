let count : int ref = ref 0
let step (n : int) : unit = count := !count + n
let next () : int = step 1; !count
