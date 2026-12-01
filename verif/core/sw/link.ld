OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS
{
  . = 0x0000;
  .text : { *(.text*) }
  . = 0x2000;                 /* hart 1 / interrupt service routine (isr_base) */
  .isr  : { *(.isr*) }
  . = 0x4000;
  .data : { *(.data*) *(.rodata*) *(.sdata*) *(.bss*) }
  /DISCARD/ : { *(.note*) *(.comment*) *(.riscv.attributes) }
}
