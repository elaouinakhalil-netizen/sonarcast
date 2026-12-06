import '../../core/engine/feeding_engine.dart';
import '../../core/engine/moon_calculator.dart';
import '../../core/engine/underwater_engine.dart';
import '../../core/localization/app_localizations.dart';

S feedingTierLabel(FeedingTier tier) => switch (tier) {
      FeedingTier.prime => S.statusPrime,
      FeedingTier.good => S.statusGood,
      FeedingTier.fair => S.statusFair,
      FeedingTier.slow => S.statusSlow,
    };

S feedingFactorLabel(FeedingFactor factor) => switch (factor) {
      FeedingFactor.dawn => S.reasonDawn,
      FeedingFactor.dusk => S.reasonDusk,
      FeedingFactor.pressureFalling => S.reasonPressureFalling,
      FeedingFactor.pressureRising => S.reasonPressureRising,
      FeedingFactor.pressureStable => S.reasonPressureStable,
      FeedingFactor.moonStrong => S.reasonMoonStrong,
      FeedingFactor.windy => S.reasonWindy,
      FeedingFactor.calmWind => S.reasonCalmWind,
      FeedingFactor.overcast => S.reasonOvercast,
      FeedingFactor.midday => S.reasonMidday,
    };

S moonPhaseLabel(MoonPhaseName phase) => switch (phase) {
      MoonPhaseName.newMoon => S.moonNew,
      MoonPhaseName.waxingCrescent => S.moonWaxingCrescent,
      MoonPhaseName.firstQuarter => S.moonFirstQuarter,
      MoonPhaseName.waxingGibbous => S.moonWaxingGibbous,
      MoonPhaseName.fullMoon => S.moonFull,
      MoonPhaseName.waningGibbous => S.moonWaningGibbous,
      MoonPhaseName.lastQuarter => S.moonLastQuarter,
      MoonPhaseName.waningCrescent => S.moonWaningCrescent,
    };

S clarityLabel(WaterClarity clarity) => switch (clarity) {
      WaterClarity.clear => S.clarityClear,
      WaterClarity.moderate => S.clarityModerate,
      WaterClarity.murky => S.clarityMurky,
    };

S lureTitleLabel(LureAdvice advice) => switch (advice) {
      LureAdvice.natural => S.lureNatural,
      LureAdvice.uvReactive => S.lureUvReactive,
      LureAdvice.highVisibility => S.lureHighVis,
      LureAdvice.darkSilhouette => S.lureNight,
    };

S lureBodyLabel(LureAdvice advice) => switch (advice) {
      LureAdvice.natural => S.lureNaturalBody,
      LureAdvice.uvReactive => S.lureUvReactiveBody,
      LureAdvice.highVisibility => S.lureHighVisBody,
      LureAdvice.darkSilhouette => S.lureNightBody,
    };
