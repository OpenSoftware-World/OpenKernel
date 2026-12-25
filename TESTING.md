# OpenKernel testing process

This is a technical document that explains in detail how you can test all of OpenKernel or a specific part of it with your own test code or together with the operating system code you have prepared based on OpenKernel.

## Before you start testing

### 1. Documents, files and reasons you need to review

* [README.md](README.md) -> A short document that explains to users and developers what OpenKernel is and what its purpose and goal are. If you read it, you will more or less understand OpenKernel.
* [CONTRIBUTING.md](CONTRIBUTING.md) -> A document that explains how you can contribute to OpenKernel, what you should pay attention to while contributing, and how you can make your contribution visible. If you read it, you can now support OpenKernel and contribute to it.
* [PRINCIPLES.md](PRINCIPLES.md) -> A text file that briefly explains OpenKernel's principles (not a document). It is designed for AI agents. If you want to develop OpenKernel with AI, tell the AI that it should take a look at this file. I also recommend that you read it. In this way, you will understand the principles of this project and can use them while developing OpenKernel.
* [TODO-HISTORY.md](TODO-HISTORY.md) -> Keeps the history of the to-do list for OpenKernel. By reading this, you will see what needs to be completed before the next major version of OpenKernel is released; in fact, if you want, you can choose a task from there yourself and do it yourself or have AI do it in a controlled way. (Please make sure you read and understand these documents. I am not against AI, but I want it to be used correctly; see it not as a machine that does everything, but as an employee, and proceed that way.)
* [SECURITY.md](SECURITY.md) -> Explains OpenKernel's security policies. By reading this file, you will learn our security policies and how you can report a security vulnerability to OpenKernel.
* [ARCHITECTURE.md](ARCHITECTURE.md) -> Explains OpenKernel's architecture in detail. By reading this file, you can clearly understand OpenKernel's architecture.
* [notes.txt](notes.txt) -> A short note from me to developers who want to start working on OpenKernel. I recommend reading it, but it is not mandatory; by reading this file, you will see a short summary of how you can start working.
* [Makefile](Makefile) -> Explains OpenKernel's build rules (make run/iso/kernel_api/all/clean). If you have different plans for OpenKernel, you can take a look at this file.

### 2. How can you prepare your computer for working on OpenKernel?

* Review the README.md, CONTRIBUTING.md, PRINCIPLES.md, TODO-HISTORY.md, SECURITY.md, ARCHITECTURE.md, notes.txt and Makefile documents/files.
* Prepare your system for the OpenKernel development environment by running the installation script prepared for your platform:
  * Linux: `chmod +x install_pkg_for_linux.sh` and `sudo ./install_pkg_for_linux.sh`
  * macOS: `chmod +x install_pkg_for_macos.sh` and `./install_pkg_for_macos.sh` (do not use sudo) (Xcode Command Line Tools + Homebrew must be available.)
  * FreeBSD: `chmod +x install_pkg_for_freebsd.sh` and `./install_pkg_for_freebsd.sh`
  * Windows: `powershell -ExecutionPolicy Bypass -File .\install_pkg_for_windows.ps1` (the default WSL2 mode supports the full workflow)

#### 1. Important warnings

* As stated below, download OpenKernel only from GitHub Releases. (The "OpenKernel_X.0.zip" in the GitHub Releases section is packaged in a way suitable for developers' use.)
* If you are thinking of downloading from the repository root and starting to use it, you will get an error during your work process about Makefile not being able to compile the files; because the OpenKernel_X.0.zip files were prepared exactly for this (so that you can create a directly ready working environment).

#### 2. Bootloader selection

* If you are going to prepare a GRUB-compatible bootloader, preferably create the following folders and work on them. (Boot/boot.asm, Boot/grub/grub.cfg; if you want to use a different path layout, edit the Makefile accordingly.)
* If you are going to use a GRUB-incompatible bootloader, that is, if you are thinking of making a bootloader from scratch yourself, remove the existing code lines in the Makefile for GRUB-compatible bootloaders and you can add the necessary paths/layouts and the build tools you will use for the bootloader you want to make. (You can preferably also compile with nasm.)

If you are going to write a GRUB-compatible bootloader:

* Please do not forget that _start and .multiboot sections must be present in boot.asm.

#### 3. Solving possible problems and advice that may be useful

* The currently available Makefile causes a sound problem on macOS and FreeBSD. (To fix this, on macOS run "./install_pkg_for_macos.sh --patch-makefile", for FreeBSD "./install_pkg_for_freebsd.sh --patch-makefile", and for the Windows platform you must run the following command: "powershell -ExecutionPolicy Bypass -File .\install_pkg_for_windows.ps1 -PatchMakefile". You must apply the command related to your system and prepare your development environment with that command.)
* Do not forget to review my operating system based on OpenKernel, [OpenSoftware-World-OS](https://github.com/OpenSoftware-World/OpenSoftware-World-OS), and use it in your virtual machine. This step helps you better understand OpenKernel's architecture and how it works, as well as its goal of being a minimal but functional kernel. (It is not mandatory; it is only recommended so that you understand how OpenKernel works.)

### 3. Before working with OpenKernel

Before starting to work with OpenKernel, I recommend that you create a special folder for your work, for example "TestOS" or any name you like. Then extract the "OpenKernel_X.0.zip" file you downloaded (X: version number) according to the instructions mentioned above into the folder you created. As a result of the extraction, your folder structure should look like this.

```
TestOS/
├── OpenKernel/
├── install_pkg_for_linux.sh
├── install_pkg_for_freebsd.sh
├── install_pkg_for_macos.sh
├── install_pkg_for_windows.ps1
├── link.ld
├── Makefile
└── notes.txt
```

Before starting to work on OpenKernel, please make sure that you have prepared your development environment in a way suitable for your operating system. For this, really make sure that you have prepared your development environment by running the file suitable for your platform from the "install_pkg_for_.....sh" files directly available in the repository according to the instructions above. (To test: "nasm --version", "qemu-system-i386 --version", "i686-elf-ld --version", "i686-elf-gcc --version", "make --version", "grub-mkrescue --version", "qemu-img --version")

### 4. While starting to work with OpenKernel

If you have prepared everything in accordance with the instructions above, it means we can now move on to the fun part. However, there is one last thing you really need to do before working with OpenKernel. Of course, to provide a compatible bootloader, you can do this: Boot/boot.asm (Multiboot header), Boot/grub/grub.cfg (GRUB bootloader settings) create these folders and files. After doing this, check the Makefile; if everything is as it should be, it means you are ready now.

* Create a main.c file or, whichever name you prefer to use, in short, create a file with a "*.c" extension that belongs to you. Then include the libraries of the components you want to test in OpenKernel (For example: ```#include <OpenKernel/Drivers/Vga/vga.h>```). After including them, by reviewing the source code of that component and reading the comments, create an experiment system for the code/function you want. That is all; then take notes of your results (you can report your suggestions for OpenKernel by opening an Issue.)

* After creating your own test/operating system files and writing your test/operating system code, please include the relevant files in the build process of the Makefile.

### 5. Build process

* You can start testing your system and taking notes of the results by running the make run or make iso command (gmake run, gmake iso if you are working on FreeBSD) (as long as your bootloader and operating system code are added to the Makefile, this command should work correctly).
* If you want to build KernelAPI, you can build KernelAPI by running the make kernel_api command (gmake kernel_api if you are working on FreeBSD).

### 6. To report a problem

* You can report the errors you encounter by opening an Issue or directly open a PR (to report a security vulnerability, you must act according to the SECURITY.md file).

## Missing features for OpenKernel

* Currently, there is no ready-to-use test infrastructure in the repository; therefore, you cannot directly download this repo and run it.

## Rules you must follow

They are written in the "CODE_OF_CONDUCT.md" file. For more information, visit this file.