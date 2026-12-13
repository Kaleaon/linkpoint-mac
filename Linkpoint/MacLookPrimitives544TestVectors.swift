import Foundation

// Mirror cycle 544 (macOS) pinned vectors for
// MacLookPrimitives544 (Android PR #345 semantic
// look primitives + canonical layout token sync).
// Each entry is "name=expected" recomputed by the
// python replica; keep in lockstep with the policy.

enum MacLookPrimitives544TestVectors {
    static let pinnedVectors544: [String] = [
        // Canonical deltas
        "swissHead=STACK", "swissCard=RULE",
        "swissSeg=TEXT", "swissChips=false",
        "swissGap=16.0",
        "brutalistSeg=TEXT", "brutalistChips=false",
        "brutalistGap=4.0",
        "cyberpunkCard=CHAMFER", "cyberpunkSeg=FILL",
        "cyberpunkChips=true", "cyberpunkGap=4.0",
        "metroVoid=true",
        "retroKey=win95", "retroHead=SWEEP",
        "retroCard=BOX", "retroSeg=FILL",
        "retroChips=false", "retroGap=8.0",
        "retroVoid=false",
        "canonicalCount=14", "extensionCount=7",
        "totalCount=21",
        // Alias resolution
        "aliasRetro=win95", "aliasArtDeco=rule_rail",
        "aliasModernGlass=liquid_glass",
        "aliasMaterial3=m3_expressive",
        "aliasSweep=lcars", "aliasTiles=metro",
        "aliasGlass=frutiger_aero",
        "resolveTrimCase=win95",
        "resolveKnown=swiss", "resolveUnknown=nil",
        "resolveBlank=nil", "resolveNil=nil",
        "displayFallback=true",
        "displayFallbackKey=polished",
        "displayResolvedFallback=false",
        // Card chrome
        "accentCap=10.0", "accentFlat=4.0",
        "accentBox=0.0", "accentSoft=0.0",
        "topRuleRULE=1.0", "topRuleBOX=0.0",
        "bottomRuleQUIET=1.0", "bottomRuleRULE=0.0",
        "elevationSoft=4.0", "elevationTonal=4.0",
        "elevationBox=0.0",
        "borderFlat=false", "borderCap=false",
        "borderTonal=false", "borderBoxZero=true",
        "borderChamferZero=true",
        "borderRuleZero=false", "borderRuleOne=true",
        "rtlAccentEdge=trailing",
        "rtlInset=10.0", "ltrAccentEdge=leading",
        "transparentAccentWidth=0.0",
        "transparentInset=0.0",
        "clickableEnabledActivatable=true",
        "clickableDisabledActivatable=false",
        "clickableDisabledTrait=false",
        "staticTrait=false", "clickableMinHeight=28.0",
        "staticMinHeight=0.0",
        // Content column / list spacing
        "spacingBoxGap4=10.0", "spacingBoxGap8=10.0",
        "spacingBoxGap16=12.0",
        "spacingChamfer=12.0", "spacingCap=12.0",
        "spacingRuleGap16=12.0",
        "spacingQuiet=14.0", "spacingFlat=14.0",
        "spacingTonal=14.0",
        "spacingSoftGap11=14.0",
        "spacingSoftGap10=12.0",
        "columnMeasure=520.0", "columnCentred=true",
        "columnNoMeasureCentred=false",
        "columnSpacingOverride=6.0",
        // Segmented chrome
        "fillOuterH=8.0", "fillOuterV=4.0",
        "fillInner=4.0", "fillSpacing=4.0",
        "fillTransparent=false", "fillBorder=true",
        "fillUnderline=0.0",
        "pivotOuterH=12.0", "pivotOuterV=2.0",
        "pivotInner=0.0", "pivotSpacing=16.0",
        "pivotScrollable=true", "pivotUnderline=3.0",
        "textOuterH=8.0", "textOuterV=0.0",
        "textSpacing=8.0", "textUnderline=2.0",
        "textDividerAlpha=0.45",
        "segEmptyVisible=false",
        "segLcarsHidden=false",
        "segLcarsShownWhenNotHiding=true",
        "segMinHeight=28.0", "segMinWidth=64.0",
        // Segment labels
        "pivotDisplay=im", "pivotA11y=IM",
        "pivotTracking=-0.25", "pivotHeadline=true",
        "fillUpperDisplay=CHAT", "fillUpperA11y=Chat",
        "fillUpperTracking=0.8",
        "textPlainDisplay=Chat", "textPlainTracking=0.0",
        // Roving selection
        "roveNext=1", "roveWrapForward=0",
        "roveWrapBack=2", "roveClampCurrent=0",
        "roveEmpty=nil",
        // Chip strips
        "chipsOnVisible=true", "chipsOffVisible=false",
        "chipsEmptyVisible=false",
        "chipsOffSwitchingReachable=true",
    ]
}
