# Cancelling what reads from a program

`FileHandle.bytes` notices a cancelled task only when something arrives, and makes other readers wait. Test Cancel with a real slow program,
not with a pretend reader, and look at what is left after the note or window that asked is closed.
