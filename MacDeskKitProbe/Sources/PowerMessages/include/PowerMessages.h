#pragma once

#include <IOKit/IOMessage.h>
#include <IOKit/pwr_mgt/IOPM.h>

// Export the SDK's macro values to Swift via Clang's enum importer.
enum {
    ProbeClamshellStateChange = kIOPMMessageClamshellStateChange,
    ProbeCanSystemSleep = kIOMessageCanSystemSleep,
    ProbeSystemWillSleep = kIOMessageSystemWillSleep,
    ProbeSystemWillNotSleep = kIOMessageSystemWillNotSleep,
    ProbeSystemWillPowerOn = kIOMessageSystemWillPowerOn,
    ProbeSystemHasPoweredOn = kIOMessageSystemHasPoweredOn
};
