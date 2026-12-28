package main

import (
	"os/exec"
	"syscall"
)

// hideConsole keeps a console window from flashing up when the scheduled,
// windowless build starts a console program.
func hideConsole(cmd *exec.Cmd) {
	const createNoWindow = 0x08000000
	cmd.SysProcAttr = &syscall.SysProcAttr{CreationFlags: createNoWindow}
}
