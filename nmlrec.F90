! nvfortran 24.7 and 26.11 defect: a namelist READ whose internal file is an
! assumed-shape character array dummy does not pass the number of records.
!
! At -O0 and -O2 alike the compiler passes pgf90io_nmlr_intern_inita_i8 (2nd
! argument) the address of a slot in the reading routine's frame for the
! record count, and never stores size (f) there (an explicit-shape dummy
! gets the store). The runtime takes whatever the stack held.
!
! fill_stack (C, fill_stack.c) leaves the value v on the stack just below
! the caller, where by_shape's frame then lies, so the record count the
! runtime gets is v:
!   v = 0      no records: iostat = -1, the defaults kept
!   v = 2      the group's '/' is on record 5: iostat = -1 after 'a'
!   v = 100    large enough: the read happens to work
! by_size (explicit shape) reads correctly for every v; gfortran reads
! correctly in both cases. See run.sh.
module nmlrec_mod
    implicit none
    real :: a = -1.
    integer :: k = -1
    namelist /t_nml/ a, k
contains
subroutine by_shape (f, ios)           ! as an FMS-style init routine's input_nml_file (:)
    character (len = *), intent (in) :: f (:)
    integer, intent (out) :: ios
    read (f, nml = t_nml, iostat = ios)
end subroutine by_shape
subroutine by_size (f, n, ios)
    integer, intent (in) :: n
    character (len = *), intent (in) :: f (n)
    integer, intent (out) :: ios
    read (f, nml = t_nml, iostat = ios)
end subroutine by_size
end module nmlrec_mod

program nmlrec
    use, intrinsic :: iso_c_binding, only: c_long
    use nmlrec_mod
    implicit none
    interface
        subroutine fill_stack (v) bind (c, name = 'fill_stack')
            import :: c_long
            integer (c_long), value :: v
        end subroutine fill_stack
    end interface
    character (len = 32) :: lines (5), arg
    integer (c_long) :: v
    integer :: ios1, ios2
    real :: a1
    integer :: k1
    lines = [character (len = 32) :: ' &t_nml', '   a = 1.5', '   k = 7', ' ', ' /']
    call get_command_argument (1, arg)
    read (arg, *) v
    a = -1.; k = -1
    call fill_stack (v)
    call by_shape (lines, ios1)
    a1 = a; k1 = k
    a = -1.; k = -1
    call fill_stack (v)
    call by_size (lines, size (lines), ios2)
    write (*, '(a,i0,a,i0,a,f4.1,a,i0,a,i0,a,f4.1,a,i0)') 'stack value ', v, &
        ': assumed shape iostat ', ios1, ' a ', a1, ' k ', k1, &
        ' | explicit shape iostat ', ios2, ' a ', a, ' k ', k
end program nmlrec
