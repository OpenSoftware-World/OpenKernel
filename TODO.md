# OpenKernel TODO List

This is a technical document that explains in detail the tasks to be done for OpenKernel including why they are required, how to perform them, and how they are considered complete.

## Points to Consider When Completing Tasks

* You are free to use AI, but when you work with AI, you must disclose this fact and review the code. As long as these conditions are met, AI-generated code may be included in OpenKernel; there is no issue with this.
* Do not copy code from the Linux, XNU, or NT kernel projects, nor should you add code to OpenKernel that is incompatible with other kernel projects. (There are no restrictions on adding code from other kernel projects, but the code you add must be compatible with OpenKernel and must be modified; it would also be helpful to specify which kernel project the code was taken from, etc.)
* When using third-party source code or libraries, the relevant license terms must be verified, and the necessary copyright and license notices must be preserved.
* Do not mark incomplete tasks as completed.
* When creating a PR (Pull Request) or providing feedback, please explain in detail which task you have completed or, if you have questions about a specific task, describe them thoroughly.
* If AI is used in development, the AI model, the AI Harness tool, and the operations performed must be specified in detail.
* Please ensure that you have completed the relevant task in accordance with its instructions and that you have achieved the desired result; our goal is to develop OpenKernel in a controlled manner.
* Please explain in detail why certain phrases were used or describe the process involved in relevant situations.

## Completion Status Indicators and Descriptions

* “X”: Indicates that the relevant task has not been completed.
* “IN PROGRESS”: Indicates that development on the relevant task is ongoing or that work on the relevant task has begun.
* “OK”: Indicates that the relevant task has been completed.
* “ERROR”: Indicates that issues were encountered during the completion phase of the task or that certain problems arose after the development phase.
* “CANCELLED”: Indicates that the task was subsequently canceled.

## Testing Status Statements and Explanations

* “TESTED”: Indicates that the task has been verified/tested.
* “NOT TESTED”: Indicates that the relevant task has not been verified or tested.
* “FAILED”: Indicates that the verification or testing phase for the relevant task failed.
* “POSTPONED”: Indicates that the verification or testing phase for the relevant task has been postponed.
* “WILL BE TESTED SOON”: Indicates that the relevant task will be verified/tested soon.

## Test result terms and explanations

* “SUCCESSFUL”: Indicates that the verification/testing phase for the relevant task was successful.
* “FAILED”: Indicates that the verification/testing phase for the relevant task failed.

## Test environment phrases and explanations

* “Virtual Machine”: Indicates that the verification/testing phase for the relevant task was performed using a virtual machine program.
* “Computer”: Indicates that the verification/testing phase for the relevant task was performed using a physical computer.

# For OpenKernel 6.0

### 1. A section explaining that the OpenKernel project must be unique compared to other kernel projects will be added to the PRINCIPLES.md file.
| Task Information | Value |
|---|---|
| Who should perform the task? | A developer should perform this task. |
| Completion Status | **OK** |
| Task completion note | The relevant section has been added to the PRINCIPLES.md file and explained in detail. (Written by OpenSoftware-World.) |
| Task priority | Low |
| Task owner | Developer |
| OpenKernel system libraries/components that can or should be used | - |
| Testing status | NOT TESTED |
| Testing environment | Computer |
| Test result | It has not been tested, so no results are available. |
| Test note | It hasn't been tested because there's no need to; as the code changes over time, we'll come to understand it better. |

 #### Why is this required?:
  * Because I do not want the OpenKernel project to contain code from Linux, XNU, NT, or other kernel projects, and I do not want a copyright infringement situation to arise against kernel projects such as XNU and NT.
 #### How will this be done?:
  * Instructions stating that OpenKernel must be a unique kernel project for AI agents will be added to the PRINCIPLES.md file.
 #### When is it considered complete?:
  * This task will be considered complete once the above-mentioned instructions for AI agents have been added to the PRINCIPLES.md file.

---

### 2. Ready-made templates will be developed that users can use to create feedback for OpenKernel.
| Task Information | Value |
|---|---|
| Who should perform the task? | A developer should perform this task. |
| Completion Status | **X** |
| Task completion note | |
| Task priority | High |
| Task owner | Developer |
| OpenKernel system libraries/components that can or should be used | - |
| Testing status | |
| Testing environment | |
| Test result | |
| Test note | |

 #### Why is this required?:
  * To allow users who wish to provide feedback for OpenKernel to express themselves easily without any extra effort, and to make developers’ jobs easier.
 #### How to do it?:
  * By adapting the relevant files in the “.github/ISSUE_TEMPLATE” directory to meet OpenKernel’s needs and include the required information.
 #### When is it considered complete?:
  * When the files in the relevant directory are organized in a way that is understandable to everyone and makes it easier for those who want to help.

---

### 3. A Dependabot system will be set up to monitor version updates for the GitHub workflows currently in place for OpenKernel.
| Task Information | Value |
|---|---|
| Who should perform the task? | A developer should perform this task. |
| Completion Status | **X** |
| Task Completion Note | |
| Task Priority | Low |
| Task Owner | Developer |
| OpenKernel system libraries/components that can or should be used | - |
| Test status | |
| Test environment | |
| Test result | |
| Test note | |

 #### Why is this required?:
  * To automate the verification of version updates in GitHub workflows.
 #### How to do it?:
  * Create a file named “dependabot.yml” in the “.github/” directory and configure it as needed.
 #### When is it considered complete?:
  * This task will be considered complete once the relevant system has been set up and run.

---

### 4. A basic-level GPU recognition/Graphics Interface driver will be written for OpenKernel.
| Task Information | Value |
|---|---|
| Who should perform the task? | This task can be performed by an AI agent or a developer; however, if an AI agent is chosen for this task, developer oversight is required for the relevant changes. |
| Completion Status | **X** |
| Task Completion Note | |
| Task Priority | Medium |
| Task Owner | AI/Developer |
| OpenKernel system libraries/components that can or should be used | “OpenKernel/Drivers/Framebuffer/Framebuffer.h”, “OpenKernel/Drivers/Vga/vga.h”, “OpenKernel/Drivers/PCIBus/pci.h”, and “OpenKernel/Kernel/Components/InterruptServices/...” (Other components may be used if necessary.) |
| Test status | |
| Test environment | |
| Test result | |
| Test note | |

 #### Why is this required?:
  * To ensure OpenKernel includes all necessary computer drivers, and a GPU driver is being added to achieve this goal. To enable OpenKernel to recognize GPU hardware and provide the necessary graphics interface for both OpenKernel and the GPU.
 #### How to do it?:
  * A “GPU/” folder will be created within the “Drivers/” folder. To obtain a basic GPU driver for the initial stage, the “gpu.h” and “gpu.c” files will be created. This will ensure that the existing GPU is recognized by OpenKernel and establish a simple graphics interface.
 #### When is it considered complete?:
  * When a basic GPU configuration/graphics interface driver is available for OpenKernel and does not contain any critical errors.

---

### 5. AHCI, ATA, Framebuffer, Keyboard, Mouse, Network, PCIBus, PIT, Serial, Sound, and VGA drivers will be developed to a level where they can be used without requiring additional driver software for OpenKernel-based operating systems. (In other words, a positive user experience will be ensured even using only the drivers provided by OpenKernel, without the need for manufacturers’ proprietary drivers.)
| Task Information | Value |
|---|---|
| Who should perform the task? | This task can be performed by an AI agent or a developer; however, if an AI agent is chosen for this task, developer oversight is required for the relevant changes. |
| Completion status | **X** |
| Task completion note | |
| Task priority | Medium |
| Task owner | AI/Developer |
| OpenKernel system libraries/components that can or should be used | “OpenKernel/Drivers/AHCI, ATA, Framebuffer, Keyboard, Mouse, Network, PCIBus, PIT, Serial, Sound, Vga/...” (Other components may be used if necessary.) |
| Test Status | |
| Test Environment | |
| Test Result | |
| Test Note | |

 #### Why is this needed?:
  * To ensure that users of any OpenKernel-based operating system have a positive experience without even having to install any additional drivers. (While this goal is not 100% achievable, making improvements in this direction would still be beneficial for OpenKernel.)
 #### How will this be done?:
  * The relevant hardware driver code in the “Drivers/” folder will be reviewed, bugs will be fixed, and the necessary improvements will be made after examining the relevant drivers.
 #### When is it considered complete?:
  * This task will be considered complete once the relevant drivers have been reviewed or, if necessary, the relevant improvements and tests have been carried out.

---

### 6. Upon reviewing OpenKernel and identifying issues that could negatively impact the user/developer experience (e.g., bugs, missing features, insufficient documentation), the necessary improvements will be made where needed.
| Task Information | Value |
|---|---|
| Who should perform the task? | A developer should perform this task. |
| Completion Status | **X** |
| Task Completion Note | |
| Task Priority | High |
| Task Owner | Developer |
| OpenKernel system libraries/components that can or should be used | To be determined during the review process. |
| Test status | |
| Test environment | |
| Test result | |
| Test note | |

 #### Why is this needed?:
  * To reduce technical debt in OpenKernel and address user experience shortcomings, resulting in stable OpenKernel releases that developers can easily use.
 #### How will it be done?:
  * The OpenKernel source code will be reviewed to identify areas that negatively impact the user/developer experience, and those areas will then be fixed.
 #### When is it considered complete?:
  * This task is considered complete once OpenKernel’s technical debt has been reduced and any issues negatively affecting the user/developer experience if present have been addressed with the necessary improvements.

---

### 7. OpenKernel version 6.0 will be released.
| Task Information | Value |
|---|---|
| Who should perform the task? | A developer should perform this task. |
| Completion Status | **X** |
| Task Completion Note | |
| Task Priority | Medium |
| Task Owner | Developer |
| OpenKernel system libraries/components that can or should be used | - |
| Test status | |
| Test environment | |
| Test result | |
| Test note | |

 #### Why is this required?:
  * To ensure that improvements made to OpenKernel starting with version 5.0 are delivered to end users in a controlled manner.
 #### How to do it?:
  * The information currently found in “Kernel/openkernel_information.h,” “KernelAPI/Information/openkernel_api_info.h,” and the relevant files in the “docs/” folder will be updated for version 6.0, and the version numbers will be changed to 6.0.
 #### When is it considered complete?:
  * This task is considered complete once the changes requested above for OpenKernel 6.0 have been fully implemented.

---