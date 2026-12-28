// System Metrics
const String topicEGpioInput = 'm/egpio/input';
const String topicEGpioOutput = 'm/egpio/output';
const String topicEGpioMonitor = 'm/egpio/monitor';
const String topicFreeRam = 'm/freeram';
const String topicHardware = 'm/hardware';
const String topicSerial = 'm/serial';
const String topicObd2EcuOn = 'm/obdc2ecu.on';
const String topicMonotonic = 'm/monotonic';
const String topicVersion = 'm/version';
const String topicTimeUtc = 'm/time/utc';
const String topicTasks = 'm/tasks';

// Network Metrics
const String topicNetConnected = 'm/net/connected';
const String topicNetGoodSq = 'm/net/good/sq';
const String topicNetIp = 'm/net/ip';
const String topicNetMdmIccid = 'm/net/mdm/iccid';
const String topicNetMdmMode = 'm/net/mdm/mode';
const String topicNetMdmModel = 'm/net/mdm/model';
const String topicNetMdmNetreg = 'm/net/mdm/netreg';
const String topicNetMdmNetwork = 'm/net/mdm/network';
const String topicNetMdmSq = 'm/net/mdm/sq';
const String topicNetMdmTemp = 'm/net/mdm/temp';
const String topicNetProvider = 'm/net/provider';
const String topicNetSq = 'm/net/sq';
const String topicNetType = 'm/net/type';
const String topicNetWifiNetwork = 'm/net/wifi/network';
const String topicNetWifiSq = 'm/net/wifi/sq';

// Server Connection Metrics
const String topicSV2Connected = 's/v2/connected';
const String topicSV2Peers = 's/v2/peers';
const String topicSV3Connected = 's/v3/connected';
const String topicSV3Peers = 's/v3/peers';

// Vehicle Battery Metrics
const String topicVB12vCurrent = 'v/b/12v/current';
const String topicVB12vVoltage = 'v/b/12v/voltage';
const String topicVB12vVoltageRef = 'v/b/12v/voltage/ref';
const String topicVB12vVoltageAlert = 'v/b/12v/voltage/alert';
const String topicVBCellTemps = 'v/b/c/temp';
const String topicVBCellTempsAlert = 'v/b/c/temp/alert';
const String topicVBCellTempsDevMax = 'v/b/c/temp/dev/max';
const String topicVBCellTempsMax = 'v/b/c/temp/max';
const String topicVBCellTempsMin = 'v/b/c/temp/min';
const String topicVBCellVoltages = 'v/b/c/voltage';
const String topicVBCellVoltagesAlert = 'v/b/c/voltage/alert';
const String topicVBCellVoltagesDevMax = 'v/b/c/voltage/dev/max';
const String topicVBCellVoltagesMax = 'v/b/c/voltage/max';
const String topicVBCellVoltagesMin = 'v/b/c/voltage/min';
const String topicVBCapacity = 'v/b/capacity';
const String topicVBConsumption = 'v/b/consumption';
const String topicVBCurrent = 'v/b/current';
const String topicVBEnergyRecd = 'v/b/energy/recd';
const String topicVBEnergyRecdTotal = 'v/b/energy/recd/total';
const String topicVBEnergyUsed = 'v/b/energy/used';
const String topicVBEnergyUsedTotal = 'v/b/energy/used/total';
const String topicVBCoulombUsed = 'v/b/coulomb/used';
const String topicVBCoulombRecd = 'v/b/coulomb/recd';
const String topicVBCoulombUsedTotal = 'v/b/coulomb/used/total';
const String topicVBCoulombRecdTotal = 'v/b/coulomb/recd/total';
const String topicVBHealth = 'v/b/health'; 
const String topicVBCac = 'v/b/cac';       
const String topicVBPLevelMin = 'v/b/p/level/min';
const String topicVBPLevelMax = 'v/b/p/level/max';
const String topicVBPLevelAvg = 'v/b/p/level/avg';
const String topicVBPLevelStddev = 'v/b/p/level/stddev';
const String topicVBPTempAvg = 'v/b/p/temp/avg';
const String topicVBPTempMax = 'v/b/p/temp/max';
const String topicVBPTempMin = 'v/b/p/temp/min';
const String topicVBPTempStddev = 'v/b/p/temp/stddev';
const String topicVBPTempStddevMax = 'v/b/p/temp/stddev/max';
const String topicVBPVoltageAvg = 'v/b/p/voltage/avg';
const String topicVBPVoltageGrad = 'v/b/p/voltage/grad';
const String topicVBPVoltageMax = 'v/b/p/voltage/max';
const String topicVBPVoltageMin = 'v/b/p/voltage/min';
const String topicVBPVoltageStddev = 'v/b/p/voltage/stddev';
const String topicVBPVoltageStddevMax = 'v/b/p/voltage/stddev/max';
const String topicVBPower = 'v/b/power';
const String topicVBRangeEst = 'v/b/range/est';
const String topicVBRangeFull = 'v/b/range/full';
const String topicVBRangeIdeal = 'v/b/range/ideal';
const String topicVBRangeSpeed = 'v/b/range/speed';
const String topicVBSoc = 'v/b/soc';
const String topicVBSoH = 'v/b/soh';
const String topicVBTemp = 'v/b/temp';
const String topicVBVoltage = 'v/b/voltage';

// Vehicle Charging Metrics
const String topicVC12vCurrent = 'v/c/12v/current';
const String topicVC12vPower = 'v/c/12v/power';
const String topicVC12vVoltage = 'v/c/12v/voltage';
const String topicVC12vTemp = 'v/c/12v/temp';
const String topicVCCharging = 'v/c/charging';
const String topicVCClimit = 'v/c/climit';
const String topicVCCurrent = 'v/c/current';
const String topicVCPower = 'v/c/power';
const String topicVCEfficiency = 'v/c/efficiency';
const String topicVCKwh = 'v/c/kwh';
const String topicVCKwhGrid = 'v/c/kwh/grid';
const String topicVCKwhGridTotal = 'v/c/kwh/grid/total';
const String topicVCPilot = 'v/c/pilot';
const String topicVCMode = 'v/c/mode'; 
const String topicVCTimerMode = 'v/c/timermode';
const String topicVCTimerStart = 'v/c/timerstart';
const String topicVCLimitRange = 'v/c/limit/range';
const String topicVCLimitSoc = 'v/c/limit/soc';
const String topicVCState = 'v/c/state';
const String topicVCSubstate = 'v/c/substate';
const String topicVCTemp = 'v/c/temp';
const String topicVCTime = 'v/c/time';
const String topicVCType = 'v/c/type';
const String topicVCVoltage = 'v/c/voltage';
const String topicVCDurationFull = 'v/c/duration/full';
const String topicVCDurationRange = 'v/c/duration/range';
const String topicVCDurationSoc = 'v/c/duration/soc';
const String topicVCTimestamp = 'v/c/timestamp';

// Vehicle Doors/Status Metrics
const String topicVDCP = 'v/d/cp';
const String topicVDFl = 'v/d/fl';
const String topicVDFr = 'v/d/fr';
const String topicVDHood = 'v/d/hood';
const String topicVDRl = 'v/d/rl';
const String topicVDRr = 'v/d/rr';
const String topicVDTrunk = 'v/d/trunk';

// Vehicle Environment/Electrical Metrics
const String topicVEAux12v = 'v/e/aux12v';
const String topicVEAwake = 'v/e/awake';
const String topicVECtrlLogin = 'v/e/c/login';
const String topicVECtrlConfig = 'v/e/c/config';
const String topicVECabinFan = 'v/e/cabinfan';
const String topicVECabinSetpoint = 'v/e/cabinsetpoint';
const String topicVECabinTemp = 'v/e/cabintemp';
const String topicVECabinIntake = 'v/e/cabinintake';
const String topicVECabinVent = 'v/e/cabinvent';
const String topicVECharging12v = 'v/e/charging12v'; 
const String topicVECooling = 'v/e/cooling';
const String topicVEDriveTime = 'v/e/drivetime';
const String topicVEDriveMode = 'v/e/drivemode';
const String topicVEGear = 'v/e/gear';
const String topicVEThrottle = 'v/e/throttle';
const String topicVEFootbrake = 'v/e/footbrake';
const String topicVEHandbrake = 'v/e/handbrake';
const String topicVERegenBrake = 'v/e/regenbrake';
const String topicVEHeadlights = 'v/e/headlights';
const String topicVEAlarm = 'v/e/alarm';
const String topicVEHeating = 'v/e/heating';
const String topicVEHvac = 'v/e/hvac';
const String topicVELocked = 'v/e/locked';
const String topicVEOn = 'v/e/on';
const String topicVEParkTime = 'v/e/parktime';
const String topicVETemp = 'v/e/temp';
const String topicVEValet = 'v/e/valet'; 
const String topicVEServiceRange = 'v/e/serv/range';
const String topicVEServiceTime = 'v/e/serv/time';

// Vehicle Generator Metrics
const String topicVGVoltage = 'v/g/voltage';
const String topicVGCurrent = 'v/g/current';
const String topicVGPower = 'v/g/power';
const String topicVGEfficiency = 'v/g/efficiency';
const String topicVGClimit = 'v/g/climit';
const String topicVGTime = 'v/g/time';
const String topicVGKwh = 'v/g/kwh';
const String topicVGKwhGrid = 'v/g/kwh/grid';
const String topicVGKwhGridTotal = 'v/g/kwh/grid/total';
const String topicVGMode = 'v/g/mode';
const String topicVGTimerMode = 'v/g/timermode';
const String topicVGTimerStart = 'v/g/timerstart';
const String topicVGState = 'v/g/state';
const String topicVGSubstate = 'v/g/substate';
const String topicVGType = 'v/g/type';
const String topicVGPilot = 'v/g/pilot';
const String topicVGGenerating = 'v/g/generating';
const String topicVGLimitRange = 'v/g/limit/range';
const String topicVGLimitSoc = 'v/g/limit/soc';
const String topicVGDurationEmpty = 'v/g/duration/empty';
const String topicVGDurationRange = 'v/g/duration/range';
const String topicVGDurationSoc = 'v/g/duration/soc';
const String topicVGTemp = 'v/g/temp';
const String topicVGTimestamp = 'v/g/timestamp';


// Vehicle Inverter Metrics
const String topicVIPower = 'v/i/power';
const String topicVITemp = 'v/i/temp';
const String topicVIEfficiency = 'v/i/efficiency';

// Vehicle Motor Metrics
const String topicVMRpm = 'v/m/rpm';
const String topicVMTemp = 'v/m/temp'; 

// Vehicle Position Metrics
const String topicVPAltitude = 'v/p/altitude';
const String topicVPDirection = 'v/p/direction';
const String topicVPGpsHdop = 'v/p/gpshdop';
const String topicVPGpsLock = 'v/p/gpslock';
const String topicVPGpsMode = 'v/p/gpsmode';
const String topicVPGpsSpeed = 'v/p/gpsspeed';
const String topicVPGpsSq = 'v/p/gpssq';
const String topicVPGpsTime = 'v/p/gpstime';
const String topicVPLatitude = 'v/p/latitude';
const String topicVPLongitude = 'v/p/longitude';
const String topicVPLocation = 'v/p/location';
const String topicVPAcceleration = 'v/p/acceleration';
const String topicVPOdometer = 'v/p/odometer';
const String topicVPSatCount = 'v/p/satcount';
const String topicVPSpeed = 'v/p/speed';
const String topicVPTrip = 'v/p/trip';
const String topicVPValetLatitude = 'v/p/valet/latitude';
const String topicVPValetLongitude = 'v/p/valet/longitude';
const String topicVPValetDistance = 'v/p/valet/distance';


// Tyre Metrics
const String topicVTAlert = 'v/t/alert';
const String topicVTPressure = 'v/t/pressure';
const String topicVTTemp = 'v/t/temp';
const String topicVTHealth = 'v/t/health';


// Vehicle Identification
const String topicVType = 'v/type';
const String topicVVin = 'v/vin';

// Topics whose payload is a list, split by ';' or else ','.
const Set<String> listTopics = {
  topicEGpioInput, topicEGpioOutput, topicEGpioMonitor,
  topicVBCellTemps, topicVBCellTempsAlert, topicVBCellTempsDevMax, topicVBCellTempsMax, topicVBCellTempsMin,
  topicVBCellVoltages, topicVBCellVoltagesAlert, topicVBCellVoltagesDevMax, topicVBCellVoltagesMax, topicVBCellVoltagesMin,
  topicVTPressure, topicVTTemp, topicVTAlert, topicVTHealth, topicVB12vVoltageAlert,
};