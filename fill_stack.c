/* Leave v in 16 KB of stack below the caller's frame (see nmlrec.F90). */
void fill_stack(long v)
{
    volatile long s[2048];
    for (int i = 0; i < 2048; i++)
        s[i] = v;
}
