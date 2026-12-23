-- What the real game has, written by tests/update_real.lua from /taverne gameprobe: don't edit.
return {
    build = "1.60.1 (71619)",
    -- Names .luacheckrc knows that this game doesn't have.
    absent = [[
        BetterDate CHAT_TIMESTAMP_FORMAT CanViewOfficerNote ChatFrame_MessageEventHandler ChatFrame_OnEvent
        GetAddOnMetadata GetItemInfo GuildRoster InterfaceOptions_AddCategory InviteUnit IsAddOnLoaded SendWho
        SetPortraitToTexture ]],
    -- What each of the game's tables has.
    tables = {
        C_AddOnProfiler = [[
            AddMeasuredCallEvent AddPerformanceMessageShown CheckForPerformanceMessage GetAddOnMetric
            GetApplicationMetric GetOverallMetric GetTicksPerSecond GetTopKAddOnsForMetric IsEnabled
            MeasureCall ]],
        C_AddOns = [[
            DisableAddOn DisableAllAddOns DoesAddOnExist DoesAddOnHaveLoadError EnableAddOn EnableAllAddOns
            GetAddOnDependencies GetAddOnEnableState GetAddOnInfo GetAddOnInterfaceVersion GetAddOnLocalTable
            GetAddOnMetadata GetAddOnName GetAddOnNotes GetAddOnOptionalDependencies GetAddOnSecurity
            GetAddOnTitle GetNumAddOns GetScriptsDisallowedForBeta IsAddOnDefaultEnabled IsAddOnLoadOnDemand
            IsAddOnLoadable IsAddOnLoaded IsAddonVersionCheckEnabled LoadAddOn ResetAddOns ResetDisabledAddOns
            SaveAddOns SetAddonVersionCheck ]],
        C_BattleNet = [[
            AreFriendTagsEnabled AreHighResTexturesInstalled AreRealIDFriendsEnabled
            AreTitleFriendCustomNamesEnabled AreTitleFriendsEnabled BNCheckBattleTagInviteToRecentAlly
            BNCheckTitleFriendInviteToUnit CanToggleHighResTexturesWithoutClientReload GetAccountInfoByGUID
            GetAccountInfoByID GetCustomTitleFriendName GetDefaultTitleWhisperTarget GetFriendAccountInfo
            GetFriendGameAccountInfo GetFriendInviteInfo GetFriendLevelFromInviteText GetFriendNumGameAccounts
            GetGameAccountInfoByGUID GetGameAccountInfoByID InstallHighResTextures InviteFriend
            IsBattleNetFriendsListEnabled IsBattleNetFriendsListSupported
            IsFriendTagSupportedForCurrentGameType IsGameAccountOnSameRealm SearchFriends SendGameData
            SendTitleFriendInviteByName SendVerifiedBattleNetFriendInvite SendWhisper SetAFK SetAppearOffline
            SetBlocked SetCustomMessage SetCustomTitleFriendName SetDND SetFriendTags ]],
        C_ChatInfo = [[
            AreOutgoingAddonChatMessagesRestricted CanPlayerSpeakLanguage CancelEmote DropCautionaryChatMessage
            GetChannelInfoFromIdentifier GetChannelRosterInfo GetChannelRuleset GetChannelRulesetForChannelID
            GetChannelShortcut GetChannelShortcutForChannelID GetChatLineSenderGUID GetChatLineSenderName
            GetChatLineText GetChatTypeName GetClubStreamIDs GetColorForChatType GetGeneralChannelID
            GetGeneralChannelLocalID GetMentorChannelID GetNumActiveChannels GetNumReservedChatWindows
            GetRegisteredAddonMessagePrefixes InChatMessagingLockdown IsAddonMessagePrefixRegistered
            IsChannelRegional IsChannelRegionalForChannelID IsChatLineCensored IsLoggingChat IsLoggingCombat
            IsPartyChannelType IsRegionalServiceAvailable IsTimerunningPlayer IsValidChatLine
            IsValidCombatFilterName PerformEmote RegisterAddonMessagePrefix ReplaceIconAndGroupExpressions
            RequestCanLocalWhisperTarget ResetDefaultZoneChannels SendAddonMessage SendAddonMessageLogged
            SendCautionaryChatMessage SendChatMessage SwapChatChannelsByChannelIndex UncensorChatLine ]],
        C_ClassColor = [[
            GetClassColor ]],
        C_Club = [[
            AcceptInvitation AddClubStreamChatChannel AdvanceStreamViewMarker AreMembersReady AssignMemberRole
            CanResolvePlayerLocationFromClubMessageData ClearAutoAdvanceStreamViewMarker
            ClearClubPresenceSubscription CompareBattleNetDisplayName CreateClub CreateStream CreateTicket
            DeclineInvitation DestroyClub DestroyMessage DestroyStream DestroyTicket
            DoesAnyCommunityHaveUnreadMessages DoesCommunityHaveMembersOfTheOppositeFaction EditClub
            EditMessage EditStream Flush FocusCommunityStreams FocusMembers FocusStream GetAssignableRoles
            GetAvatarIdList GetClubCapacity GetClubInfo GetClubLimits GetClubMembers GetClubPrivileges
            GetClubStreamNotificationSettings GetCommunityNameResultText GetGuildClubId
            GetInfoFromLastCommunityChatLine GetInvitationCandidates GetInvitationInfo GetInvitationsForClub
            GetInvitationsForSelf GetLastTicketResponse GetMemberInfo GetMemberInfoForSelf GetMessageInfo
            GetMessageRanges GetMessagesBefore GetMessagesInRange GetStreamInfo GetStreamViewMarker GetStreams
            GetSubscribedClubs GetTickets IsAccountMuted IsBeginningOfStream IsEnabled IsRestricted
            IsSubscribedToStream KickMember LeaveClub RedeemTicket RequestInvitationsForClub
            RequestMoreMessagesBefore RequestTicket RequestTickets RevokeInvitation SendBattleTagFriendRequest
            SendCharacterInvitation SendInvitation SendMessage SendTitleFriendRequest
            SetAutoAdvanceStreamViewMarker SetAvatarTexture SetClubMemberNote SetClubPresenceSubscription
            SetClubStreamNotificationSettings SetCommunityID SetFavorite SetSocialQueueingEnabled
            ShouldAllowClubType UnfocusAllStreams UnfocusMembers UnfocusStream ValidateText ]],
        C_DateAndTime = [[
            AdjustTimeByDays AdjustTimeByMinutes AdjustTimeByMonths CompareCalendarTime
            GetCalendarTimeFromEpoch GetCurrentCalendarTime GetSecondsUntilDailyReset
            GetSecondsUntilWeeklyReset GetServerTimeLocal GetWeeklyResetStartTime IsDayTime ]],
        C_EventUtils = [[
            IsCallbackEvent IsEventValid ]],
        C_FriendList = [[
            AddFriend AddIgnore AddOrDelIgnore AddOrRemoveFriend DelIgnore DelIgnoreByIndex GetFriendInfo
            GetFriendInfoByIndex GetIgnoreName GetNumFriends GetNumIgnores GetNumOnlineFriends GetNumWhoResults
            GetSelectedFriend GetSelectedIgnore GetWhoInfo GetWhoRaceFilters IsFriend IsIgnored IsIgnoredByGuid
            IsLegacyFriendSystemEnabled IsOnIgnoredList RemoveFriend RemoveFriendByIndex SendWho SetFriendNotes
            SetFriendNotesByIndex SetSelectedFriend SetSelectedIgnore SetWhoToUi ShowFriends SortWho ]],
        C_GuildInfo = [[
            AreGuildEventsEnabled CanEditOfficerNote CanSpeakInGuildChat CanViewOfficerNote Demote Disband
            GetGuildNewsInfo GetGuildRankOrder GetGuildTabardInfo GetInfoText GetMOTD GetPreferredPlaySettings
            GetPreferredPlaySettingsFeatures GuildControlGetRankFlags GuildRoster Invite
            IsDiscordStreamSeparate IsEncounterGuildNewsEnabled IsGuildOfficer IsGuildRankAssignmentAllowed
            IsGuildReputationEnabled Leave MemberExistsByName Promote QueryGuildMemberRecipes
            QueryGuildMembersForRecipe RemoveFromGuild RequestGuildRename RequestGuildRenameRefund
            RequestPreferredPlaySettings RequestRenameNameCheck RequestRenameStatus SetGuildRankOrder
            SetInfoText SetLeader SetMOTD SetNote SetPreferredPlaySettings Uninvite ]],
        C_Item = [[
            ActionBindsItem BindEnchant CanBeRefunded CanItemTransmogAppearance CanScrapItem CanViewItemPowers
            ConfirmBindOnUse ConfirmDeleteItem ConfirmNoRefundOnUse ConfirmOnUse DeleteItem DoesItemContainSpec
            DoesItemExist DoesItemExistByID DoesItemMatchBonusTreeReplacement DoesItemMatchSpellItemCondition
            DoesItemMatchTargetEnchantingSpell DoesItemMatchTrackJump DropItemOnUnit EndBoundTradeable
            EndRefund EquipItemByName GetAppliedItemTransmogInfo GetBaseItemTransmogInfo GetCurrentItemLevel
            GetCurrentItemTransmogInfo GetDelvePreviewItemLink GetDelvePreviewItemQuality
            GetDetailedItemLevelInfo GetFirstTriggeredSpellForItem GetItemChildInfo GetItemClassInfo
            GetItemConversionOutputIcon GetItemCooldown GetItemCount GetItemCreationContext GetItemFamily
            GetItemGUID GetItemGem GetItemGemID GetItemID GetItemIDByGUID GetItemIDForItemInfo GetItemIcon
            GetItemIconByID GetItemInfo GetItemInfoInstant GetItemInventorySlotInfo GetItemInventorySlotKey
            GetItemInventoryType GetItemInventoryTypeByID GetItemLearnTransmogSet GetItemLink GetItemLinkByGUID
            GetItemLocation GetItemMaxStackSize GetItemMaxStackSizeByID GetItemName GetItemNameByID
            GetItemNumAddedSockets GetItemNumSockets GetItemQuality GetItemQualityByID GetItemQualityColor
            GetItemSetInfo GetItemSpecInfo GetItemSpell GetItemStatDelta GetItemStats GetItemSubClassInfo
            GetItemUniqueness GetItemUniquenessByID GetItemUpgradeInfo GetLimitedCurrencyItemInfo
            GetSetBonusesForSpecializationByItemID GetStackCount GetWeaponEnchantInfo IsAnimaItemByID
            IsArtifactPowerItem IsBound IsBoundToAccountUntilEquip IsConsumableItem IsCorruptedItem
            IsCosmeticItem IsCurioItem IsCurrentItem IsDecorItem IsDressableItemByID IsEquippableItem
            IsEquippedItem IsEquippedItemType IsHarmfulItem IsHelpfulItem IsItemBindToAccount
            IsItemBindToAccountUntilEquip IsItemConduit IsItemConvertibleAndValidForPlayer IsItemCorrupted
            IsItemCorruptionRelated IsItemCorruptionResistant IsItemDataCached IsItemDataCachedByID
            IsItemGUIDInInventory IsItemInRange IsItemKeystoneByID IsItemSpecificToPlayerClass IsLocked
            IsRelicItem IsUsableItem ItemHasRange LockItem LockItemByGUID PickupItem ReplaceEnchant
            ReplaceTradeEnchant ReplaceTradeskillEnchant RequestLoadItemData RequestLoadItemDataByID UnlockItem
            UnlockItemByGUID UseItemByName ]],
        C_LFGList = [[
            AcceptInvite ApplyToGroup CanActiveEntryUseAutoAccept CanCreateQuestGroup CanCreateScenarioGroup
            CancelApplication ClearApplicationTextFields ClearCreationTextFields ClearSearchResults
            ClearSearchTextFields ConfirmCensoredActiveEntry CopyActiveEntryInfoToCreationFields CreateListing
            CreateScenarioListing DeclineApplicant DeclineInvite DoesCensoredTextMatch
            DoesEntryTitleMatchPrebuiltTitle GetActiveEntryInfo GetActivityFullName GetActivityGroupInfo
            GetActivityIDForQuestID GetActivityInfoExpensive GetActivityInfoTable GetAdvancedFilter
            GetApplicantBestDungeonScore GetApplicantDungeonScoreForListing GetApplicantInfo
            GetApplicantMemberInfo GetApplicantMemberStats GetApplicantPvpRatingInfoForListing GetApplicants
            GetApplicationInfo GetApplications GetAvailableActivities GetAvailableActivityGroups
            GetAvailableCategories GetAvailableLanguageSearchFilter GetAvailableRoles
            GetDefaultLanguageSearchFilter GetFilteredSearchResults GetGroupLeaverCountsByRole
            GetKeystoneForActivity GetLanguageSearchFilter GetLfgCategoryInfo GetNumApplicants
            GetNumApplications GetNumInvitedApplicantMembers GetNumPendingApplicantMembers
            GetOwnedKeystoneActivityAndGroupAndLevel GetPlaystyleString GetPremadeGroupFinderStyle
            GetRoleCheckInfo GetSearchResultEncounterInfo GetSearchResultFriends GetSearchResultInfo
            GetSearchResultLeaderInfo GetSearchResultMemberCounts GetSearchResultPlayerInfo GetSearchResults
            HasActiveEntryInfo HasActivityList HasSearchResultInfo InviteApplicant
            IsCensoredActiveEntryUnresolved IsCurrentlyApplying IsPlayerAuthenticatedForLFG
            IsPlayerValidForEndgameFieldEdits IsPremadeGroupFinderEnabled ListingUsesEndgameEditRestrictions
            RefreshApplicants RemoveApplicant RemoveListing ReportGroupAsAdvertisement
            RequestAvailableActivities RevealCensoredActiveEntry RevealCensoredSearchResult SaveAdvancedFilter
            SaveLanguageSearchFilter Search SetApplicantMemberRole SetEntryTitle SetSearchToActivity
            SetSearchToQuestID SetSearchToScenarioID UpdateListing ValidateRequiredDungeonScore
            ValidateRequiredPvpRatingForActivity ]],
        C_Map = [[
            CanSetUserWaypointOnMap ClearUserWaypoint CloseWorldMapInteraction GetAreaInfo GetBestMapForUnit
            GetBountySetMaps GetFallbackWorldMapID GetMapArtBackgroundAtlas GetMapArtHelpTextPosition
            GetMapArtID GetMapArtLayerTextures GetMapArtLayers GetMapArtZoneTextPosition GetMapBannersForMap
            GetMapChildrenInfo GetMapDisplayInfo GetMapGroupID GetMapGroupMembersInfo
            GetMapHighlightInfoAtPosition GetMapHighlightPulseInfo GetMapInfo GetMapInfoAtPosition GetMapLevels
            GetMapLinksForMap GetMapPosFromWorldPos GetMapRectOnMap GetMapWorldSize GetPlayerMapPosition
            GetUserWaypoint GetUserWaypointFromHyperlink GetUserWaypointHyperlink GetUserWaypointPositionForMap
            GetWorldPosFromMapPos HasUserWaypoint IsCityMap IsMapValidForNavBarDropdown MapHasArt OpenWorldMap
            RequestPreloadMap SetUserWaypoint ]],
        C_PartyInfo = [[
            AllowedToDoPartyConversion CanFormCrossFactionParties CanInvite CanStartInstanceAbandonVote
            ChallengeModeRestrictionsActive ConfirmConvertToRaid ConfirmInviteTravelPass ConfirmInviteUnit
            ConfirmLeaveParty ConfirmReadyCheck ConfirmRequestInviteFromUnit ConvertToParty ConvertToRaid
            DelveTeleportOut DemoteAssistant DoCountdown DoReadyCheck GetActiveCategories
            GetAvailableLootMethods GetInstanceAbandonShutdownTime GetInstanceAbandonVoteCooldownTime
            GetInstanceAbandonVoteRequirements GetInstanceAbandonVoteResponse GetInstanceAbandonVoteTime
            GetInviteConfirmationInvalidQueues GetInviteReferralInfo GetLootMethod GetLootMethodStyle
            GetMinItemLevel GetMinLevel GetNumInstanceAbandonGroupVoteResponses GetRestrictPings InviteUnit
            IsChallengeModeActive IsChallengeModeKeystoneOwner IsCrossFactionParty IsDelveComplete
            IsDelveInProgress IsGUIDInGroup IsLootMethodAvailable IsPartyFull IsPartyInJailersTower
            IsPartyWalkIn IsRaidListEnabled IsRaidListSupported LeaveParty PromoteToAssistant PromoteToLeader
            RequestInviteFromUnit SetEveryoneIsAssistant SetInstanceAbandonVoteResponse SetLootMethod
            SetRestrictPings StartInstanceAbandonVote UninviteUnit ]],
        C_QuestLog = [[
            AbandonQuest AddQuestWatch AddWorldQuestWatch CanAbandonQuest DoesQuestAwardReputationWithFaction
            GetAbandonQuest GetAbandonQuestItems GetActivePreyQuest GetActiveThreatMaps GetAllCompletedQuestIDs
            GetBountiesForMapID GetBountySetInfoForMapID GetDistanceSqToQuest GetHeaderIndexForQuest GetInfo
            GetLogIndexForQuestID GetMapForQuestPOIs GetMaxNumQuests GetMaxNumQuestsCanAccept GetNextWaypoint
            GetNextWaypointForMap GetNextWaypointText GetNumQuestLogEntries GetNumQuestObjectives
            GetNumQuestWatches GetNumWorldQuestWatches GetQuestAdditionalHighlights GetQuestDetailsTheme
            GetQuestDifficultyLevel GetQuestIDForLogIndex GetQuestIDForQuestWatchIndex
            GetQuestIDForWorldQuestWatchIndex GetQuestLogMajorFactionReputationRewards GetQuestLogPortraitGiver
            GetQuestObjectives GetQuestRewardCurrencies GetQuestRewardCurrencyInfo GetQuestTagInfo
            GetQuestTimers GetQuestType GetQuestWatchType GetQuestsOnMap GetRequiredMoney GetSelectedQuest
            GetSuggestedGroupSize GetTimeAllowed GetTitleForLogIndex GetTitleForQuestID GetTrivialRange
            GetZoneStoryInfo HasActiveThreats IsAccountQuest IsComplete IsEliteQuest IsFailed IsImportantQuest
            IsMetaQuest IsOnMap IsOnQuest IsPushableQuest IsQuestBounty IsQuestCalling IsQuestCriteriaForBounty
            IsQuestDisabledForSession IsQuestFlaggedCompleted IsQuestFlaggedCompletedOnAccount
            IsQuestFromContentPush IsQuestInvasion IsQuestReplayable IsQuestReplayedRecently IsQuestTask
            IsQuestTrivial IsRepeatableQuest IsThreatQuest IsUnitOnQuest IsWorldQuest QuestCanHaveWarModeBonus
            QuestContainsFirstTimeRepBonusForPlayer QuestHasQuestSessionBonus QuestHasWarModeBonus
            QuestIgnoresAccountCompletedFiltering ReadyForTurnIn RemoveQuestWatch RemoveWorldQuestWatch
            RequestLoadQuestByID SetAbandonQuest SetMapForQuestPOIs SetSelectedQuest ShouldDisplayTimeRemaining
            ShouldShowQuestRewards SortQuestWatches UnitIsRelatedToActiveQuest UpdateCampaignHeaders ]],
        C_RestrictedActions = [[
            CheckAllowProtectedFunctions GetAddOnRestrictionState IsAddOnRestrictionActive ]],
        C_SkillInfo = [[
            AbandonSkill CollapseSkillHeader ExpandSkillHeader GetNumSkillLines GetSelectedSkill
            GetSkillLineInfo GetSkillLineInfoByID SetSelectedSkill ]],
        C_Spell = [[
            CancelAutoRepeatSpell CancelItemTempEnchantment CancelSpellByID DoesSpellExist
            EnableSpellRangeCheck GetAuraStatChanges GetBaseSpell GetDeadlyDebuffInfo GetItemCooldown
            GetItemModifiedAppearancesApplied GetLastCategoryCooldownSource GetMawPowerBorderAtlasBySpellID
            GetMawPowerLinkBySpellID GetMawPowerRarityInfoBySpellID GetOverrideSpell GetSchoolString
            GetSpellAutoCast GetSpellCastCount GetSpellChargeDuration GetSpellCharges GetSpellCooldown
            GetSpellCooldownDuration GetSpellDescription GetSpellDescriptionForItemLocation
            GetSpellDisplayCount GetSpellIDForSpellIdentifier GetSpellInfo GetSpellLevelLearned GetSpellLink
            GetSpellLossOfControlCooldown GetSpellLossOfControlCooldownDuration
            GetSpellLossOfControlCooldownInfo GetSpellMaxCumulativeAuraApplications GetSpellName
            GetSpellPowerCost GetSpellQueueWindow GetSpellSkillLineAbilityRank GetSpellSubtext GetSpellTexture
            GetSpellTradeSkillLink GetTargetSpellID GetVisibilityInfo IsActiveSpell IsAutoAttackSpell
            IsAutoRepeatSpell IsClassTalentSpell IsConsumableSpell IsCurrentSpell IsExternalDefensive
            IsPressHoldReleaseSpell IsPriorityAura IsPvPTalentSpell IsRangedAutoAttackSpell IsSelfBuff
            IsSpellCrowdControl IsSpellDataCached IsSpellDisabled IsSpellHarmful IsSpellHelpful
            IsSpellImportant IsSpellInRange IsSpellPassive IsSpellUsable PickupSpell
            PlaceTargetingSpellAtCursor RequestLoadSpellData SetSpellAutoCastEnabled SpellHasRange
            TargetSpellChecksItemCondition TargetSpellIsEnchanting TargetSpellJumpsUpgradeTrack
            TargetSpellReplacesBonusTree ToggleSpellAutoCast ]],
        C_Texture = [[
            ClearTitleIconTexture GetAtlasElementID GetAtlasElements GetAtlasExists GetAtlasID GetAtlasInfo
            GetFilenameFromFileDataID GetTitleIconTexture IsTitleIconTextureReady SetTitleIconTexture
            SetURLTexture ]],
        C_Timer = [[
            After NewTicker NewTimedSignalMap NewTimer ]],
        C_TradeSkillUI = [[
            AnyRecipeCategoriesFiltered AreAnyInventorySlotsFiltered CanObliterateCursorItem
            CanStoreEnchantInItem CanTradeSkillListLink CanTradeSkillShowCraftingUI CancelProfessionRespec
            CheckRespecNPC ClearInventorySlotFilter ClearPendingObliterateItem ClearRecipeCategoryFilter
            ClearRecipeSourceTypeFilter CloseObliterumForge CloseTradeSkill ConfirmProfessionRespec
            CraftEnchant CraftRecipe CraftSalvage DoesRecraftingRecipeAcceptItem
            DropPendingObliterateItemFromCursor GetAllFilterableInventorySlots
            GetAllFilterableInventorySlotsCount GetAllProfessionTradeSkillLines GetAllRecipeIDs
            GetBaseProfessionInfo GetCategories GetCategoryInfo GetChildProfessionInfo GetChildProfessionInfos
            GetConcentrationCurrencyID GetCraftableCount GetCraftingOperationInfo
            GetCraftingOperationInfoForOrder GetCraftingReagentBonusText GetCraftingTargetItems
            GetDependentReagents GetEnchantItems GetFactionSpecificOutputItem GetFilterableInventorySlotName
            GetFilterableInventorySlots GetFilteredRecipeIDs GetGatheringOperationInfo GetHideUnownedFlags
            GetItemCraftedQualityByItemInfo GetItemCraftedQualityInfo GetItemReagentQualityByItemInfo
            GetItemReagentQualityInfo GetItemSlotModifications GetItemSlotModificationsForOrder
            GetObliterateSpellID GetOnlyShowFirstCraftRecipes GetOnlyShowMakeableRecipes
            GetOnlyShowSkillUpRecipes GetOriginalCraftRecipeID GetPendingObliterateItemID
            GetPendingObliterateItemLink GetProfessionByInventorySlot GetProfessionChildSkillLineID
            GetProfessionForCursorItem GetProfessionInfoByRecipeID GetProfessionInfoBySkillLineID
            GetProfessionInventorySlots GetProfessionNameForSkillLineAbility GetProfessionSkillLineID
            GetProfessionSlots GetProfessionSpells GetQualitiesForRecipe GetReagentDifficultyText
            GetReagentSlotStatus GetRecipeCooldown GetRecipeDescription GetRecipeInfo
            GetRecipeInfoForSkillLineAbility GetRecipeItemLevelFilter GetRecipeItemLink GetRecipeItemNameFilter
            GetRecipeItemQualityInfo GetRecipeLink GetRecipeOutputItemData GetRecipeQualityItemIDs
            GetRecipeQualityReagentLink GetRecipeRequirements GetRecipeSchematic GetRecipeSourceText
            GetRecipesTracked GetRecraftItems GetRecraftRemovalWarnings GetRemainingRecasts
            GetSalvagableItemIDs GetShowLearned GetShowUnlearned GetSkillLineForGear GetSourceTypeFilter
            GetSubCategories GetTradeSkillDisplayName GetTradeSkillLineForRecipe GetTradeSkillListLink
            GetTradeSkillTexture HasFavoriteOrderRecipes HasNoReagentCost IsAnyRecipeFromSource
            IsDataSourceChanging IsEnchantTargetValid IsGuildTradeSkillsEnabled IsInventorySlotFiltered
            IsNPCCrafting IsNearProfessionSpellFocus IsOriginalCraftRecipeLearned IsRecipeCategoryFiltered
            IsRecipeFavorite IsRecipeFirstCraft IsRecipeInBaseSkillLine IsRecipeInSkillLine
            IsRecipeProfessionLearned IsRecipeRepeating IsRecipeSearchInProgress IsRecipeSourceTypeFiltered
            IsRecipeTracked IsRecraftItemEquipped IsRecraftReagentValid IsRuneforging IsTradeSkillGuild
            IsTradeSkillGuildMember IsTradeSkillLinked IsTradeSkillReady ObliterateItem OpenRecipe
            OpenTradeSkill RecraftLimitCategoryValid RecraftRecipe RecraftRecipeForOrder SetInventorySlotFilter
            SetOnlyShowAvailableForOrders SetOnlyShowFirstCraftRecipes SetOnlyShowMakeableRecipes
            SetOnlyShowSkillUpRecipes SetProfessionChildSkillLineID SetRecipeCategoryFilter SetRecipeFavorite
            SetRecipeItemLevelFilter SetRecipeItemNameFilter SetRecipeSourceTypeFilter SetRecipeTracked
            SetShowLearned SetShowUnlearned SetSourceTypeFilter StopRecipeRepeat ]],
        C_XMLUtil = [[
            GetTemplateInfo GetTemplates ]],
    },
    -- The methods of each kind of frame.
    methods = {
        Animation = [[
            AddAccessRestrictions AddForbiddenAspects AddSecretAspect CanBeAccessedInContext ClearParentKey
            GetAccessRestrictions GetDebugName GetDuration GetElapsed GetEndDelay GetForbiddenAspects
            GetFromAlpha GetInheritableForbiddenAspects GetName GetObjectTable GetObjectType GetOrder GetParent
            GetParentKey GetProgress GetRegionParent GetScript GetSmoothProgress GetSmoothing GetStartDelay
            GetTarget GetToAlpha HasAccessConstraints HasAnyAccessRestrictions HasAnyForbiddenAspects
            HasAnySecretAspect HasScript HasSecretAspect HasSecretValues HookScript IsDelaying IsDone
            IsForbidden IsObjectType IsPaused IsPlaying IsPreventingSecretValues IsStopped Pause Play Restart
            SetChildKey SetDuration SetEndDelay SetForbidden SetFromAlpha SetOrder SetParent SetParentKey
            SetPlaying SetScript SetSmoothProgress SetSmoothing SetStartDelay SetTarget SetTargetKey
            SetTargetName SetTargetParent SetToAlpha SetToDefaults Stop ]],
        AnimationGroup = [[
            AddAccessRestrictions AddForbiddenAspects AddSecretAspect CanBeAccessedInContext ClearParentKey
            CreateAnimation Finish GetAccessRestrictions GetAnimationSpeedMultiplier GetAnimations GetDebugName
            GetDuration GetElapsed GetForbiddenAspects GetInheritableForbiddenAspects GetLoopState GetLooping
            GetName GetObjectTable GetObjectType GetParent GetParentKey GetProgress GetScript
            HasAccessConstraints HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasScript
            HasSecretAspect HasSecretValues HookScript IsDone IsForbidden IsObjectType IsPaused IsPendingFinish
            IsPlaying IsPreventingSecretValues IsReverse IsSetToFinalAlpha Pause Play RemoveAnimations Restart
            SetAnimationSpeedMultiplier SetForbidden SetLooping SetParentKey SetPlaying SetScript SetToDefaults
            SetToFinalAlpha Stop ]],
        Button = [[
            AbortDrag AddAccessRestrictions AddForbiddenAspects AddRoleset AddSecretAspect AdjustPointsOffset
            CanBeAccessedInContext CanChangeAttribute CanChangeProtectedState CanPropagateMouseClicks
            CanPropagateMouseMotion ClearAllPoints ClearAlphaGradient ClearAttribute ClearAttributes
            ClearDisabledTexture ClearHighlightTexture ClearNormalTexture ClearParentKey ClearPoint
            ClearPointsOffset ClearPushedTexture ClearScripts Click CollapsesLayout CreateAnimationGroup
            CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics
            DesaturateHierarchy Disable DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent Enable
            EnableDrawLayer EnableGamePadButton EnableGamePadStick EnableKeyboard EnableMouse EnableMouseMotion
            EnableMouseWheel ExecuteAttribute FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAttribute GetBottom GetBoundsRect GetButtonState GetCenter GetChildren
            GetClampRectInsets GetDebugName GetDisabledFontObject GetDisabledTexture GetDontSavePosition
            GetEffectiveAlpha GetEffectiveScale GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers
            GetFontString GetForbiddenAspects GetFrameLevel GetFrameStrata GetHeight GetHighestFrameLevel
            GetHighlightFontObject GetHighlightTexture GetHitRectInsets GetHyperlinksEnabled GetID
            GetInheritableForbiddenAspects GetLeft GetMotionScriptsWhileDisabled GetName GetNormalFontObject
            GetNormalTexture GetNumChildren GetNumPoints GetNumRegions GetObjectTable GetObjectType
            GetOnUpdateMode GetParent GetParentKey GetPoint GetPointByName GetPropagateKeyboardInput
            GetPushedTextOffset GetPushedTexture GetRaisedFrameLevel GetRect GetRegions GetResizeBounds
            GetRight GetRolesetNames GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript GetSize
            GetSourceLocation GetText GetTextHeight GetTextWidth GetTop GetWidth GetWindow HasAccessConstraints
            HasAlphaGradient HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect
            HasFixedFrameLevel HasFixedFrameStrata HasScript HasSecretAspect HasSecretValues Hide HookScript
            InterceptStartDrag Intersects IsAnchoringRestricted IsAnchoringSecret IsClampedToScreen IsCollapsed
            IsDragging IsDrawLayerEnabled IsEnabled IsEventRegistered IsForbidden IsFrameBuffer
            IsGamePadButtonEnabled IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds
            IsIgnoringParentAlpha IsIgnoringParentScale IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled
            IsMouseMotionEnabled IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsMovable IsObjectLoaded
            IsObjectType IsPreventingSecretValues IsProtected IsRectValid IsResizable IsRolesetFiltered IsShown
            IsToplevel IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower MouseDown MouseUp Raise
            RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForClicks RegisterForDrag
            RegisterForMouse RegisterUnitEvent RegisterUnitEventCallback RemoveRoleset ResizeToBoundsRect
            RotateTextures SetAllPoints SetAlpha SetAlphaFromBoolean SetAlphaGradient SetAttribute
            SetAttributeNoHandler SetButtonState SetClampRectInsets SetClampedToScreen SetClipsChildren
            SetCollapsesLayout SetDisabledAtlas SetDisabledFontObject SetDisabledTexture SetDontSavePosition
            SetDrawLayerEnabled SetEnabled SetFixedFrameLevel SetFixedFrameStrata SetFlattensRenderLayers
            SetFontString SetForbidden SetFormattedText SetFrameLevel SetFrameStrata SetHeight
            SetHighlightAtlas SetHighlightFontObject SetHighlightLocked SetHighlightTexture SetHitRectInsets
            SetHyperlinkPropagateToParent SetHyperlinksEnabled SetID SetIgnoreParentAlpha SetIgnoreParentScale
            SetIgnoringChildrenForBounds SetIsFrameBuffer SetMotionScriptsWhileDisabled SetMouseClickEnabled
            SetMouseMotionEnabled SetMovable SetNormalAtlas SetNormalFontObject SetNormalTexture
            SetOnUpdateMode SetParent SetParentKey SetPassThroughButtons SetPoint SetPointsOffset
            SetPropagateKeyboardInput SetPropagateMouseClicks SetPropagateMouseMotion SetPushedAtlas
            SetPushedTextOffset SetPushedTexture SetResizable SetResizeBounds SetRolesets
            SetRoundLayoutToNearestPixel SetScale SetScript SetShown SetSize SetText SetToDefaults SetToplevel
            SetUserPlaced SetUsingParentLevel SetWidth SetWindow ShouldButtonPassThrough Show StartMoving
            StartSizing StopAnimating StopMovingOrSizing UnlockHighlight UnregisterAllEvents UnregisterEvent ]],
        CheckButton = [[
            AbortDrag AddAccessRestrictions AddForbiddenAspects AddRoleset AddSecretAspect AdjustPointsOffset
            CanBeAccessedInContext CanChangeAttribute CanChangeProtectedState CanPropagateMouseClicks
            CanPropagateMouseMotion ClearAllPoints ClearAlphaGradient ClearAttribute ClearAttributes
            ClearDisabledTexture ClearHighlightTexture ClearNormalTexture ClearParentKey ClearPoint
            ClearPointsOffset ClearPushedTexture ClearScripts Click CollapsesLayout CreateAnimationGroup
            CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics
            DesaturateHierarchy Disable DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent Enable
            EnableDrawLayer EnableGamePadButton EnableGamePadStick EnableKeyboard EnableMouse EnableMouseMotion
            EnableMouseWheel ExecuteAttribute FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAttribute GetBottom GetBoundsRect GetButtonState GetCenter GetChecked
            GetCheckedTexture GetChildren GetClampRectInsets GetDebugName GetDisabledCheckedTexture
            GetDisabledFontObject GetDisabledTexture GetDontSavePosition GetEffectiveAlpha GetEffectiveScale
            GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers GetFontString GetForbiddenAspects
            GetFrameLevel GetFrameStrata GetHeight GetHighestFrameLevel GetHighlightFontObject
            GetHighlightTexture GetHitRectInsets GetHyperlinksEnabled GetID GetInheritableForbiddenAspects
            GetLeft GetMotionScriptsWhileDisabled GetName GetNormalFontObject GetNormalTexture GetNumChildren
            GetNumPoints GetNumRegions GetObjectTable GetObjectType GetOnUpdateMode GetParent GetParentKey
            GetPoint GetPointByName GetPropagateKeyboardInput GetPushedTextOffset GetPushedTexture
            GetRaisedFrameLevel GetRect GetRegions GetResizeBounds GetRight GetRolesetNames
            GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript GetSize GetSourceLocation GetText
            GetTextHeight GetTextWidth GetTop GetWidth GetWindow HasAccessConstraints HasAlphaGradient
            HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasFixedFrameLevel
            HasFixedFrameStrata HasScript HasSecretAspect HasSecretValues Hide HookScript InterceptStartDrag
            Intersects IsAnchoringRestricted IsAnchoringSecret IsClampedToScreen IsCollapsed IsDragging
            IsDrawLayerEnabled IsEnabled IsEventRegistered IsForbidden IsFrameBuffer IsGamePadButtonEnabled
            IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds IsIgnoringParentAlpha
            IsIgnoringParentScale IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled
            IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsMovable IsObjectLoaded IsObjectType
            IsPreventingSecretValues IsProtected IsRectValid IsResizable IsRolesetFiltered IsShown IsToplevel
            IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower MouseDown MouseUp Raise
            RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForClicks RegisterForDrag
            RegisterForMouse RegisterUnitEvent RegisterUnitEventCallback RemoveRoleset ResizeToBoundsRect
            RotateTextures SetAllPoints SetAlpha SetAlphaFromBoolean SetAlphaGradient SetAttribute
            SetAttributeNoHandler SetButtonState SetChecked SetCheckedTexture SetClampRectInsets
            SetClampedToScreen SetClipsChildren SetCollapsesLayout SetDisabledAtlas SetDisabledCheckedTexture
            SetDisabledFontObject SetDisabledTexture SetDontSavePosition SetDrawLayerEnabled SetEnabled
            SetFixedFrameLevel SetFixedFrameStrata SetFlattensRenderLayers SetFontString SetForbidden
            SetFormattedText SetFrameLevel SetFrameStrata SetHeight SetHighlightAtlas SetHighlightFontObject
            SetHighlightLocked SetHighlightTexture SetHitRectInsets SetHyperlinkPropagateToParent
            SetHyperlinksEnabled SetID SetIgnoreParentAlpha SetIgnoreParentScale SetIgnoringChildrenForBounds
            SetIsFrameBuffer SetMotionScriptsWhileDisabled SetMouseClickEnabled SetMouseMotionEnabled
            SetMovable SetNormalAtlas SetNormalFontObject SetNormalTexture SetOnUpdateMode SetParent
            SetParentKey SetPassThroughButtons SetPoint SetPointsOffset SetPropagateKeyboardInput
            SetPropagateMouseClicks SetPropagateMouseMotion SetPushedAtlas SetPushedTextOffset SetPushedTexture
            SetResizable SetResizeBounds SetRolesets SetRoundLayoutToNearestPixel SetScale SetScript SetShown
            SetSize SetText SetToDefaults SetToplevel SetUserPlaced SetUsingParentLevel SetWidth SetWindow
            ShouldButtonPassThrough Show StartMoving StartSizing StopAnimating StopMovingOrSizing
            UnlockHighlight UnregisterAllEvents UnregisterEvent ]],
        Cooldown = [[
            AbortDrag AddAccessRestrictions AddForbiddenAspects AddRoleset AddSecretAspect AdjustPointsOffset
            CanBeAccessedInContext CanChangeAttribute CanChangeProtectedState CanPropagateMouseClicks
            CanPropagateMouseMotion Clear ClearAllPoints ClearAlphaGradient ClearAttribute ClearAttributes
            ClearParentKey ClearPoint ClearPointsOffset ClearScripts CollapsesLayout CreateAnimationGroup
            CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics
            DesaturateHierarchy DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent
            EnableDrawLayer EnableGamePadButton EnableGamePadStick EnableKeyboard EnableMouse EnableMouseMotion
            EnableMouseWheel ExecuteAttribute FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAttribute GetBottom GetBoundsRect GetCenter GetChildren GetClampRectInsets
            GetCooldownDisplayDuration GetCooldownDuration GetCooldownTimes GetCountdownAbbrevThreshold
            GetCountdownFontString GetCountdownFormatter GetCountdownMillisecondsThreshold GetDebugName
            GetDontSavePosition GetDrawBling GetDrawEdge GetDrawSwipe GetEdgeScale GetEffectiveAlpha
            GetEffectiveScale GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers GetForbiddenAspects
            GetFrameLevel GetFrameStrata GetHeight GetHideCountdownNumbers GetHighestFrameLevel
            GetHitRectInsets GetHyperlinksEnabled GetID GetInheritableForbiddenAspects GetLeft
            GetMinimumCountdownDuration GetName GetNumChildren GetNumPoints GetNumRegions GetObjectTable
            GetObjectType GetOnUpdateMode GetParent GetParentKey GetPoint GetPointByName
            GetPropagateKeyboardInput GetRaisedFrameLevel GetRect GetRegions GetResizeBounds GetReverse
            GetRight GetRolesetNames GetRotation GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript
            GetSize GetSourceLocation GetTop GetUseAuraDisplayTime GetWidth GetWindow HasAccessConstraints
            HasAlphaGradient HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect
            HasFixedFrameLevel HasFixedFrameStrata HasScript HasSecretAspect HasSecretValues Hide HookScript
            InterceptStartDrag Intersects IsAnchoringRestricted IsAnchoringSecret IsClampedToScreen IsCollapsed
            IsDragging IsDrawLayerEnabled IsEventRegistered IsForbidden IsFrameBuffer IsGamePadButtonEnabled
            IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds IsIgnoringParentAlpha
            IsIgnoringParentScale IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled
            IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsMovable IsObjectLoaded IsObjectType IsPaused
            IsPreventingSecretValues IsProtected IsRectValid IsResizable IsRolesetFiltered IsShown IsToplevel
            IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower MouseDown MouseUp Pause Raise
            RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForDrag RegisterUnitEvent
            RegisterUnitEventCallback RemoveRoleset ResizeToBoundsRect Resume RotateTextures SetAllPoints
            SetAlpha SetAlphaFromBoolean SetAlphaGradient SetAttribute SetAttributeNoHandler SetBlingTexture
            SetClampRectInsets SetClampedToScreen SetClipsChildren SetCollapsesLayout SetCooldown
            SetCooldownDuration SetCooldownFromDurationObject SetCooldownFromExpirationTime SetCooldownUNIX
            SetCountdownAbbrevThreshold SetCountdownFont SetCountdownFormatter
            SetCountdownMillisecondsThreshold SetDontSavePosition SetDrawBling SetDrawEdge SetDrawLayerEnabled
            SetDrawSwipe SetEdgeColor SetEdgeScale SetEdgeTexture SetFixedFrameLevel SetFixedFrameStrata
            SetFlattensRenderLayers SetForbidden SetFrameLevel SetFrameStrata SetHeight SetHideCountdownNumbers
            SetHighlightLocked SetHitRectInsets SetHyperlinkPropagateToParent SetHyperlinksEnabled SetID
            SetIgnoreParentAlpha SetIgnoreParentScale SetIgnoringChildrenForBounds SetIsFrameBuffer
            SetMinimumCountdownDuration SetMouseClickEnabled SetMouseMotionEnabled SetMovable SetOnUpdateMode
            SetParent SetParentKey SetPassThroughButtons SetPaused SetPoint SetPointsOffset
            SetPropagateKeyboardInput SetPropagateMouseClicks SetPropagateMouseMotion SetResizable
            SetResizeBounds SetReverse SetRolesets SetRotation SetRoundLayoutToNearestPixel SetScale SetScript
            SetShown SetSize SetSwipeColor SetSwipeTexture SetTexCoordRange SetToDefaults SetToplevel
            SetUseAuraDisplayTime SetUseCircularEdge SetUserPlaced SetUsingParentLevel SetWidth SetWindow
            ShouldButtonPassThrough Show StartMoving StartSizing StopAnimating StopMovingOrSizing
            UnlockHighlight UnregisterAllEvents UnregisterEvent ]],
        EditBox = [[
            AbortDrag AddAccessRestrictions AddForbiddenAspects AddHistoryLine AddRoleset AddSecretAspect
            AdjustPointsOffset CanBeAccessedInContext CanChangeAttribute CanChangeProtectedState
            CanPropagateMouseClicks CanPropagateMouseMotion ClearAllPoints ClearAlphaGradient ClearAttribute
            ClearAttributes ClearFocus ClearHighlightText ClearHistory ClearParentKey ClearPoint
            ClearPointsOffset ClearScripts CollapsesLayout CreateAnimationGroup CreateFontString CreateLine
            CreateMaskTexture CreateTexture CreateVectorGraphics DesaturateHierarchy Disable DisableDrawLayer
            DoesClipChildren DoesHyperlinkPropagateToParent Enable EnableDrawLayer EnableGamePadButton
            EnableGamePadStick EnableKeyboard EnableMouse EnableMouseMotion EnableMouseWheel ExecuteAttribute
            FocusEnter FocusExit GetAccessRestrictions GetAlpha GetAltArrowKeyMode GetAnimationGroups
            GetAttribute GetBlinkSpeed GetBottom GetBoundsRect GetCenter GetChildren GetClampRectInsets
            GetCursorPosition GetDebugName GetDisplayText GetDontSavePosition GetEffectiveAlpha
            GetEffectiveScale GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers GetFont GetFontObject
            GetForbiddenAspects GetFrameLevel GetFrameStrata GetHeight GetHighestFrameLevel GetHighlightColor
            GetHistoryLines GetHitRectInsets GetHyperlinksEnabled GetID GetIndentedWordWrap
            GetInheritableForbiddenAspects GetInputLanguage GetJustifyH GetJustifyV GetLeft GetMaxBytes
            GetMaxLetters GetName GetNumChildren GetNumLetters GetNumLines GetNumPoints GetNumRegions GetNumber
            GetObjectTable GetObjectType GetOnUpdateMode GetParent GetParentKey GetPoint GetPointByName
            GetPropagateKeyboardInput GetRaisedFrameLevel GetRect GetRegions GetResizeBounds GetRight
            GetRolesetNames GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript GetShadowColor
            GetShadowOffset GetSize GetSourceLocation GetSpacing GetText GetTextColor GetTextInsets GetTop
            GetUTF8CursorPosition GetVisibleTextByteLimit GetWidth GetWindow HasAccessConstraints
            HasAlphaGradient HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect
            HasFixedFrameLevel HasFixedFrameStrata HasFocus HasScript HasSecretAspect HasSecretValues HasText
            Hide HighlightText HookScript Insert InterceptStartDrag Intersects IsAlphabeticOnly
            IsAnchoringRestricted IsAnchoringSecret IsAutoFocus IsClampedToScreen IsCollapsed
            IsCountInvisibleLetters IsDragging IsDrawLayerEnabled IsEnabled IsEventRegistered IsForbidden
            IsFrameBuffer IsGamePadButtonEnabled IsGamePadStickEnabled IsHighlightLocked
            IsIgnoringChildrenForBounds IsIgnoringParentAlpha IsIgnoringParentScale IsInIMECompositionMode
            IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled IsMouseMotionFocus
            IsMouseOver IsMouseWheelEnabled IsMovable IsMultiLine IsNumeric IsNumericFullRange IsObjectLoaded
            IsObjectType IsPassword IsPreventingSecretValues IsProtected IsRectValid IsResizable
            IsRolesetFiltered IsSecureText IsShown IsToplevel IsUserPlaced IsUsingParentLevel IsVisible
            LockHighlight Lower MouseDown MouseUp Raise RegisterAllEvents RegisterEvent RegisterEventCallback
            RegisterForDrag RegisterUnitEvent RegisterUnitEventCallback RemoveRoleset ResetInputMode
            ResizeToBoundsRect RotateTextures SetAllPoints SetAlpha SetAlphaFromBoolean SetAlphaGradient
            SetAlphabeticOnly SetAltArrowKeyMode SetAttribute SetAttributeNoHandler SetAutoFocus SetBlinkSpeed
            SetClampRectInsets SetClampedToScreen SetClipsChildren SetCollapsesLayout SetCountInvisibleLetters
            SetCursorPosition SetDontSavePosition SetDrawLayerEnabled SetEnabled SetFixedFrameLevel
            SetFixedFrameStrata SetFlattensRenderLayers SetFocus SetFont SetFontObject SetForbidden
            SetFrameLevel SetFrameStrata SetHeight SetHighlightColor SetHighlightLocked SetHistoryLines
            SetHitRectInsets SetHyperlinkPropagateToParent SetHyperlinksEnabled SetID SetIgnoreParentAlpha
            SetIgnoreParentScale SetIgnoringChildrenForBounds SetIndentedWordWrap SetIsFrameBuffer SetJustifyH
            SetJustifyV SetMaxBytes SetMaxLetters SetMouseClickEnabled SetMouseMotionEnabled SetMovable
            SetMultiLine SetNumber SetNumeric SetNumericFullRange SetOnUpdateMode SetParent SetParentKey
            SetPassThroughButtons SetPassword SetPoint SetPointsOffset SetPropagateKeyboardInput
            SetPropagateMouseClicks SetPropagateMouseMotion SetResizable SetResizeBounds SetRolesets
            SetRoundLayoutToNearestPixel SetScale SetScript SetSecureText SetSecurityDisablePaste
            SetSecurityDisableSetText SetShadowColor SetShadowOffset SetShown SetSize SetSpacing SetText
            SetTextColor SetTextInsets SetToDefaults SetToplevel SetUserPlaced SetUsingParentLevel
            SetVisibleTextByteLimit SetWidth SetWindow ShouldButtonPassThrough Show StartMoving StartSizing
            StopAnimating StopMovingOrSizing ToggleInputLanguage UnlockHighlight UnregisterAllEvents
            UnregisterEvent ]],
        FontString = [[
            AddAccessRestrictions AddForbiddenAspects AddSecretAspect AdjustPointsOffset
            CalculateScreenAreaFromCharacterSpan CanBeAccessedInContext CanChangeProtectedState CanNonSpaceWrap
            CanPropagateMouseClicks CanPropagateMouseMotion CanWordWrap ClearAllPoints ClearAlphaGradient
            ClearParentKey ClearPoint ClearPointsOffset ClearScripts ClearText CollapsesLayout
            CreateAnimationGroup EnableMouse EnableMouseMotion EnableMouseWheel FindCharacterIndexAtCoordinate
            FocusEnter FocusExit GetAccessRestrictions GetAlpha GetAlphaGradient GetAnimationGroups GetBottom
            GetCenter GetDebugName GetDrawLayer GetEffectiveScale GetFieldSize GetFont GetFontHeight
            GetFontObject GetForbiddenAspects GetHeight GetIndentedWordWrap GetInheritableForbiddenAspects
            GetJustifyH GetJustifyV GetLeft GetLineHeight GetMaxLines GetName GetNumLines GetNumPoints
            GetObjectTable GetObjectType GetParent GetParentKey GetPoint GetPointByName GetRect GetRight
            GetRotation GetRoundLayoutToNearestPixel GetScale GetScaleAnimationMode GetScaledRect GetScript
            GetShadowColor GetShadowOffset GetSize GetSmoothScaling GetSourceLocation GetSpacing
            GetStringHeight GetStringWidth GetText GetTextColor GetTextScale GetTop GetUnboundedStringWidth
            GetUnboundedStringWidthForText GetVertexColor GetWidth GetWrappedWidth HasAccessConstraints
            HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasScript HasSecretAspect
            HasSecretValues Hide HookScript Intersects IsAnchoringRestricted IsAnchoringSecret IsCollapsed
            IsDragging IsForbidden IsIgnoringParentAlpha IsIgnoringParentScale IsMouseClickEnabled
            IsMouseEnabled IsMouseMotionEnabled IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled
            IsObjectLoaded IsObjectType IsPreventingSecretValues IsProtected IsRectValid IsShown IsTruncated
            IsVisible MouseDown MouseUp OnColorsUpdated SetAllPoints SetAlpha SetAlphaFromBoolean
            SetAlphaGradient SetCollapsesLayout SetDesaturateEmbeddedTextures SetDrawLayer SetFixedColor
            SetFont SetFontHeight SetFontObject SetForbidden SetFormattedText SetHeight SetIgnoreParentAlpha
            SetIgnoreParentScale SetIndentedWordWrap SetJustifyH SetJustifyV SetMaxLines SetMouseClickEnabled
            SetMouseMotionEnabled SetNonSpaceWrap SetParent SetParentKey SetPassThroughButtons SetPoint
            SetPointsOffset SetPropagateMouseClicks SetPropagateMouseMotion SetRotation
            SetRoundLayoutToNearestPixel SetScale SetScaleAnimationMode SetScript SetShadowColor
            SetShadowOffset SetShown SetSize SetSmoothScaling SetSpacing SetText SetTextColor SetTextHeight
            SetTextScale SetTextToFit SetToDefaults SetVertexColor SetVertexColorFromBoolean SetWidth
            SetWordWrap ShouldButtonPassThrough Show StopAnimating ]],
        Frame = [[
            AbortDrag AddAccessRestrictions AddForbiddenAspects AddRoleset AddSecretAspect AdjustPointsOffset
            CanBeAccessedInContext CanChangeAttribute CanChangeProtectedState CanPropagateMouseClicks
            CanPropagateMouseMotion ClearAllPoints ClearAlphaGradient ClearAttribute ClearAttributes
            ClearParentKey ClearPoint ClearPointsOffset ClearScripts CollapsesLayout CreateAnimationGroup
            CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics
            DesaturateHierarchy DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent
            EnableDrawLayer EnableGamePadButton EnableGamePadStick EnableKeyboard EnableMouse EnableMouseMotion
            EnableMouseWheel ExecuteAttribute FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAttribute GetBottom GetBoundsRect GetCenter GetChildren GetClampRectInsets
            GetDebugName GetDontSavePosition GetEffectiveAlpha GetEffectiveScale
            GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers GetForbiddenAspects GetFrameLevel
            GetFrameStrata GetHeight GetHighestFrameLevel GetHitRectInsets GetHyperlinksEnabled GetID
            GetInheritableForbiddenAspects GetLeft GetName GetNumChildren GetNumPoints GetNumRegions
            GetObjectTable GetObjectType GetOnUpdateMode GetParent GetParentKey GetPoint GetPointByName
            GetPropagateKeyboardInput GetRaisedFrameLevel GetRect GetRegions GetResizeBounds GetRight
            GetRolesetNames GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript GetSize
            GetSourceLocation GetTop GetWidth GetWindow HasAccessConstraints HasAlphaGradient
            HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasFixedFrameLevel
            HasFixedFrameStrata HasScript HasSecretAspect HasSecretValues Hide HookScript InterceptStartDrag
            Intersects IsAnchoringRestricted IsAnchoringSecret IsClampedToScreen IsCollapsed IsDragging
            IsDrawLayerEnabled IsEventRegistered IsForbidden IsFrameBuffer IsGamePadButtonEnabled
            IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds IsIgnoringParentAlpha
            IsIgnoringParentScale IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled
            IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsMovable IsObjectLoaded IsObjectType
            IsPreventingSecretValues IsProtected IsRectValid IsResizable IsRolesetFiltered IsShown IsToplevel
            IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower MouseDown MouseUp Raise
            RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForDrag RegisterUnitEvent
            RegisterUnitEventCallback RemoveRoleset ResizeToBoundsRect RotateTextures SetAllPoints SetAlpha
            SetAlphaFromBoolean SetAlphaGradient SetAttribute SetAttributeNoHandler SetClampRectInsets
            SetClampedToScreen SetClipsChildren SetCollapsesLayout SetDontSavePosition SetDrawLayerEnabled
            SetFixedFrameLevel SetFixedFrameStrata SetFlattensRenderLayers SetForbidden SetFrameLevel
            SetFrameStrata SetHeight SetHighlightLocked SetHitRectInsets SetHyperlinkPropagateToParent
            SetHyperlinksEnabled SetID SetIgnoreParentAlpha SetIgnoreParentScale SetIgnoringChildrenForBounds
            SetIsFrameBuffer SetMouseClickEnabled SetMouseMotionEnabled SetMovable SetOnUpdateMode SetParent
            SetParentKey SetPassThroughButtons SetPoint SetPointsOffset SetPropagateKeyboardInput
            SetPropagateMouseClicks SetPropagateMouseMotion SetResizable SetResizeBounds SetRolesets
            SetRoundLayoutToNearestPixel SetScale SetScript SetShown SetSize SetToDefaults SetToplevel
            SetUserPlaced SetUsingParentLevel SetWidth SetWindow ShouldButtonPassThrough Show StartMoving
            StartSizing StopAnimating StopMovingOrSizing UnlockHighlight UnregisterAllEvents UnregisterEvent ]],
        GameTooltip = [[
            AbortDrag AddAccessRestrictions AddAtlas AddDoubleLine AddFontStrings AddForbiddenAspects AddLine
            AddRoleset AddSecretAspect AddTexture AdjustPointsOffset AppendText CanBeAccessedInContext
            CanChangeAttribute CanChangeProtectedState CanPropagateMouseClicks CanPropagateMouseMotion
            ClearAllPoints ClearAlphaGradient ClearAttribute ClearAttributes ClearLines ClearPadding
            ClearParentKey ClearPoint ClearPointsOffset ClearScripts CollapsesLayout CopyTooltip
            CreateAnimationGroup CreateFontString CreateLine CreateMaskTexture CreateTexture
            CreateVectorGraphics DesaturateHierarchy DisableDrawLayer DoesClipChildren
            DoesHyperlinkPropagateToParent EnableDrawLayer EnableGamePadButton EnableGamePadStick
            EnableKeyboard EnableMouse EnableMouseMotion EnableMouseWheel ExecuteAttribute FadeOut FocusEnter
            FocusExit GetAccessRestrictions GetAlpha GetAnchorType GetAnimationGroups GetAttribute GetBottom
            GetBoundsRect GetCenter GetChildren GetClampRectInsets GetCustomLineSpacing GetDebugName
            GetDontSavePosition GetEffectiveAlpha GetEffectiveScale GetEffectivelyFlattensRenderLayers
            GetFlattensRenderLayers GetForbiddenAspects GetFrameLevel GetFrameStrata GetHeight
            GetHighestFrameLevel GetHitRectInsets GetHyperlinksEnabled GetID GetInheritableForbiddenAspects
            GetLeft GetLeftLine GetMinimumWidth GetName GetNumChildren GetNumPoints GetNumRegions
            GetObjectTable GetObjectType GetOnUpdateMode GetOwner GetPadding GetParent GetParentKey GetPoint
            GetPointByName GetPropagateKeyboardInput GetRaisedFrameLevel GetRect GetRegions GetResizeBounds
            GetRight GetRightLine GetRolesetNames GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript
            GetSize GetSourceLocation GetTop GetWidth GetWindow HasAccessConstraints HasAlphaGradient
            HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasFixedFrameLevel
            HasFixedFrameStrata HasScript HasSecretAspect HasSecretValues Hide HookScript InterceptStartDrag
            Intersects IsAnchoringRestricted IsAnchoringSecret IsClampedToScreen IsCollapsed IsDragging
            IsDrawLayerEnabled IsEventRegistered IsForbidden IsFrameBuffer IsGamePadButtonEnabled
            IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds IsIgnoringParentAlpha
            IsIgnoringParentScale IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled
            IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsMovable IsObjectLoaded IsObjectType IsOwned
            IsPreventingSecretValues IsProtected IsRectValid IsResizable IsRolesetFiltered IsShown IsToplevel
            IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower MouseDown MouseUp NumLines Raise
            RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForDrag RegisterUnitEvent
            RegisterUnitEventCallback RemoveRoleset ResizeToBoundsRect RotateTextures SetAllPoints
            SetAllowShowWithNoLines SetAlpha SetAlphaFromBoolean SetAlphaGradient SetAnchorType SetAttribute
            SetAttributeNoHandler SetClampRectInsets SetClampedToScreen SetClipsChildren SetCollapsesLayout
            SetCustomLineSpacing SetCustomWordWrapMinWidth SetDontSavePosition SetDrawLayerEnabled
            SetFixedFrameLevel SetFixedFrameStrata SetFlattensRenderLayers SetForbidden SetFrameLevel
            SetFrameStack SetFrameStrata SetHeight SetHighlightLocked SetHitRectInsets
            SetHyperlinkPropagateToParent SetHyperlinksEnabled SetID SetIgnoreParentAlpha SetIgnoreParentScale
            SetIgnoringChildrenForBounds SetIsFrameBuffer SetMinimumWidth SetMouseClickEnabled
            SetMouseMotionEnabled SetMovable SetObjectTooltipPosition SetOnUpdateMode SetOwner SetPadding
            SetParent SetParentKey SetPassThroughButtons SetPoint SetPointsOffset SetPropagateKeyboardInput
            SetPropagateMouseClicks SetPropagateMouseMotion SetResizable SetResizeBounds SetRolesets
            SetRoundLayoutToNearestPixel SetScale SetScript SetShown SetShrinkToFitWrapped SetSize SetText
            SetToDefaults SetToplevel SetUserPlaced SetUsingParentLevel SetWidth SetWindow
            ShouldButtonPassThrough Show StartMoving StartSizing StopAnimating StopMovingOrSizing
            UnlockHighlight UnregisterAllEvents UnregisterEvent ]],
        MaskTexture = [[
            AddAccessRestrictions AddForbiddenAspects AddSecretAspect AdjustPointsOffset CanBeAccessedInContext
            CanChangeProtectedState CanPropagateMouseClicks CanPropagateMouseMotion ClearAllPoints
            ClearParentKey ClearPoint ClearPointsOffset ClearRadialProgressBar ClearSVG ClearScripts
            ClearTextureSlice ClearVertexOffsets CollapsesLayout CreateAnimationGroup EnableMouse
            EnableMouseMotion EnableMouseWheel FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAtlas GetBlendMode GetBottom GetCenter GetDebugName GetDesaturation
            GetDrawLayer GetEffectiveScale GetForbiddenAspects GetHeight GetHorizTile
            GetInheritableForbiddenAspects GetLeft GetName GetNumPoints GetObjectTable GetObjectType GetParent
            GetParentKey GetPoint GetPointByName GetRadialProgressBarEndOffset GetRadialProgressBarFeather
            GetRadialProgressBarPercent GetRadialProgressBarReverse GetRadialProgressBarStartOffset GetRect
            GetRight GetRotation GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript GetSize
            GetSourceLocation GetTexCoord GetTexelSnappingBias GetTexture GetTextureFileID GetTextureFilePath
            GetTextureSliceMargins GetTextureSliceMode GetTop GetVertTile GetVertexColor GetVertexOffset
            GetWidth HasAccessConstraints HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect
            HasScript HasSecretAspect HasSecretValues Hide HookScript Intersects IsAnchoringRestricted
            IsAnchoringSecret IsBlockingLoadRequested IsCollapsed IsDesaturated IsDragging IsForbidden
            IsIgnoringParentAlpha IsIgnoringParentScale IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled
            IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsObjectLoaded IsObjectType
            IsPreventingSecretValues IsProtected IsRectValid IsShown IsSnappingToPixelGrid IsVisible MouseDown
            MouseUp ResetTexCoord SetAllPoints SetAlpha SetAlphaFromBoolean SetAtlas SetBlendMode
            SetBlockingLoadsRequested SetCollapsesLayout SetColorTexture SetDesaturated SetDesaturation
            SetDrawLayer SetForbidden SetGradient SetHeight SetHorizTile SetIgnoreParentAlpha
            SetIgnoreParentScale SetMask SetMouseClickEnabled SetMouseMotionEnabled SetParent SetParentKey
            SetPassThroughButtons SetPoint SetPointsOffset SetPropagateMouseClicks SetPropagateMouseMotion
            SetRadialProgressBarEndOffset SetRadialProgressBarFeather SetRadialProgressBarPercent
            SetRadialProgressBarReverse SetRadialProgressBarStartOffset SetRotation
            SetRoundLayoutToNearestPixel SetSVG SetScale SetScript SetShown SetSize SetSnapToPixelGrid
            SetSpriteSheetCell SetTexCoord SetTexelSnappingBias SetTexture SetTextureSliceMargins
            SetTextureSliceMode SetToDefaults SetVertTile SetVertexColor SetVertexColorFromBoolean
            SetVertexOffset SetWidth ShouldButtonPassThrough Show StopAnimating ]],
        ScrollFrame = [[
            AbortDrag AddAccessRestrictions AddForbiddenAspects AddRoleset AddSecretAspect AdjustPointsOffset
            CanBeAccessedInContext CanChangeAttribute CanChangeProtectedState CanPropagateMouseClicks
            CanPropagateMouseMotion ClearAllPoints ClearAlphaGradient ClearAttribute ClearAttributes
            ClearParentKey ClearPoint ClearPointsOffset ClearScripts CollapsesLayout CreateAnimationGroup
            CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics
            DesaturateHierarchy DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent
            EnableDrawLayer EnableGamePadButton EnableGamePadStick EnableKeyboard EnableMouse EnableMouseMotion
            EnableMouseWheel ExecuteAttribute FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAttribute GetBottom GetBoundsRect GetCenter GetChildren GetClampRectInsets
            GetDebugName GetDontSavePosition GetEffectiveAlpha GetEffectiveScale
            GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers GetForbiddenAspects GetFrameLevel
            GetFrameStrata GetHeight GetHighestFrameLevel GetHitRectInsets GetHorizontalScroll
            GetHorizontalScrollRange GetHyperlinksEnabled GetID GetInheritableForbiddenAspects GetLeft GetName
            GetNumChildren GetNumPoints GetNumRegions GetObjectTable GetObjectType GetOnUpdateMode GetParent
            GetParentKey GetPoint GetPointByName GetPropagateKeyboardInput GetRaisedFrameLevel GetRect
            GetRegions GetResizeBounds GetRight GetRolesetNames GetRoundLayoutToNearestPixel GetScale
            GetScaledRect GetScript GetScrollChild GetSize GetSourceLocation GetTop GetVerticalScroll
            GetVerticalScrollRange GetWidth GetWindow HasAccessConstraints HasAlphaGradient
            HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasFixedFrameLevel
            HasFixedFrameStrata HasScript HasSecretAspect HasSecretValues Hide HookScript InterceptStartDrag
            Intersects IsAnchoringRestricted IsAnchoringSecret IsClampedToScreen IsCollapsed IsDragging
            IsDrawLayerEnabled IsEventRegistered IsForbidden IsFrameBuffer IsGamePadButtonEnabled
            IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds IsIgnoringParentAlpha
            IsIgnoringParentScale IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled
            IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsMovable IsObjectLoaded IsObjectType
            IsPreventingSecretValues IsProtected IsRectValid IsResizable IsRolesetFiltered IsShown IsToplevel
            IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower MouseDown MouseUp Raise
            RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForDrag RegisterUnitEvent
            RegisterUnitEventCallback RemoveRoleset ResizeToBoundsRect RotateTextures SetAllPoints SetAlpha
            SetAlphaFromBoolean SetAlphaGradient SetAttribute SetAttributeNoHandler SetClampRectInsets
            SetClampedToScreen SetClipsChildren SetCollapsesLayout SetDontSavePosition SetDrawLayerEnabled
            SetFixedFrameLevel SetFixedFrameStrata SetFlattensRenderLayers SetForbidden SetFrameLevel
            SetFrameStrata SetHeight SetHighlightLocked SetHitRectInsets SetHorizontalScroll
            SetHyperlinkPropagateToParent SetHyperlinksEnabled SetID SetIgnoreParentAlpha SetIgnoreParentScale
            SetIgnoringChildrenForBounds SetIsFrameBuffer SetMouseClickEnabled SetMouseMotionEnabled SetMovable
            SetOnUpdateMode SetParent SetParentKey SetPassThroughButtons SetPoint SetPointsOffset
            SetPropagateKeyboardInput SetPropagateMouseClicks SetPropagateMouseMotion SetResizable
            SetResizeBounds SetRolesets SetRoundLayoutToNearestPixel SetScale SetScript SetScrollChild SetShown
            SetSize SetToDefaults SetToplevel SetUserPlaced SetUsingParentLevel SetVerticalScroll SetWidth
            SetWindow ShouldButtonPassThrough Show StartMoving StartSizing StopAnimating StopMovingOrSizing
            UnlockHighlight UnregisterAllEvents UnregisterEvent UpdateScrollChildRect ]],
        ScrollingMessageFrame = [[
            AbortDrag AddAccessRestrictions AddForbiddenAspects AddRoleset AddSecretAspect AdjustPointsOffset
            CanBeAccessedInContext CanChangeAttribute CanChangeProtectedState CanPropagateMouseClicks
            CanPropagateMouseMotion ClearAllPoints ClearAlphaGradient ClearAttribute ClearAttributes
            ClearParentKey ClearPoint ClearPointsOffset ClearScripts CollapsesLayout CreateAnimationGroup
            CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics
            DesaturateHierarchy DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent
            EnableDrawLayer EnableGamePadButton EnableGamePadStick EnableKeyboard EnableMouse EnableMouseMotion
            EnableMouseWheel ExecuteAttribute FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAttribute GetBottom GetBoundsRect GetCenter GetChildren GetClampRectInsets
            GetDebugName GetDontSavePosition GetEffectiveAlpha GetEffectiveScale
            GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers GetForbiddenAspects GetFrameLevel
            GetFrameStrata GetHeight GetHighestFrameLevel GetHitRectInsets GetHyperlinksEnabled GetID
            GetInheritableForbiddenAspects GetLeft GetName GetNumChildren GetNumPoints GetNumRegions
            GetObjectTable GetObjectType GetOnUpdateMode GetParent GetParentKey GetPoint GetPointByName
            GetPropagateKeyboardInput GetRaisedFrameLevel GetRect GetRegions GetResizeBounds GetRight
            GetRolesetNames GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript GetSize
            GetSourceLocation GetTop GetWidth GetWindow HasAccessConstraints HasAlphaGradient
            HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasFixedFrameLevel
            HasFixedFrameStrata HasScript HasSecretAspect HasSecretValues Hide HookScript InterceptStartDrag
            Intersects IsAnchoringRestricted IsAnchoringSecret IsClampedToScreen IsCollapsed IsDragging
            IsDrawLayerEnabled IsEventRegistered IsForbidden IsFrameBuffer IsGamePadButtonEnabled
            IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds IsIgnoringParentAlpha
            IsIgnoringParentScale IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled
            IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsMovable IsObjectLoaded IsObjectType
            IsPreventingSecretValues IsProtected IsRectValid IsResizable IsRolesetFiltered IsShown IsToplevel
            IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower MouseDown MouseUp Raise
            RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForDrag RegisterUnitEvent
            RegisterUnitEventCallback RemoveRoleset ResizeToBoundsRect RotateTextures SetAllPoints SetAlpha
            SetAlphaFromBoolean SetAlphaGradient SetAttribute SetAttributeNoHandler SetClampRectInsets
            SetClampedToScreen SetClipsChildren SetCollapsesLayout SetDontSavePosition SetDrawLayerEnabled
            SetFixedFrameLevel SetFixedFrameStrata SetFlattensRenderLayers SetForbidden SetFrameLevel
            SetFrameStrata SetHeight SetHighlightLocked SetHitRectInsets SetHyperlinkPropagateToParent
            SetHyperlinksEnabled SetID SetIgnoreParentAlpha SetIgnoreParentScale SetIgnoringChildrenForBounds
            SetIsFrameBuffer SetMouseClickEnabled SetMouseMotionEnabled SetMovable SetOnUpdateMode SetParent
            SetParentKey SetPassThroughButtons SetPoint SetPointsOffset SetPropagateKeyboardInput
            SetPropagateMouseClicks SetPropagateMouseMotion SetResizable SetResizeBounds SetRolesets
            SetRoundLayoutToNearestPixel SetScale SetScript SetShown SetSize SetToDefaults SetToplevel
            SetUserPlaced SetUsingParentLevel SetWidth SetWindow ShouldButtonPassThrough Show StartMoving
            StartSizing StopAnimating StopMovingOrSizing UnlockHighlight UnregisterAllEvents UnregisterEvent
            AcquireFontString AcquireHighlightTexture AddMessage AddOnDisplayRefreshedCallback
            AdjustMessageColors AtBottom AtTop BackFillMessage CalculateLineAlphaValueFromTimestamp
            CalculateLineSpacing CalculateNumVisibleLines CalculateSelectingCharacterIndicesForVisibleLine
            CallOnDisplayRefreshed CanEffectivelyFade Clear FindCharacterAndLineIndexAtCoordinate
            ForEachMessage ForEachMessageInfoText ForEachVisibleLineText GatherSelectedText GetFadeDuration
            GetFading GetFont GetFontObject GetIndentedWordWrap GetInsertMode GetJustifyH GetJustifyV
            GetMaxLines GetMaxScrollRange GetMessageInfo GetNumMessages GetNumVisibleLines
            GetOnLineRightClickedCallback GetOnScrollChangedCallback GetOnTextCopiedCallback
            GetPagingScrollAmount GetScaledCursorPosition GetScrollOffset GetShadowColor GetShadowOffset
            GetSpacing GetTextColor GetTimeVisible HasFontObject InitializeFontString InitializeFontableFrame
            IsScrollAllowed IsSelectingText IsTextCopyable MakeFontObjectCustom MarkDisplayDirty
            MarkLayoutDirty OnColorsUpdated OnFontObjectUpdated OnPostEvent OnPostHide OnPostMouseDown
            OnPostMouseUp OnPostShow OnPostUpdate OnPreLoad OnPreSizeChanged PackageEntry PageDown PageUp
            RefreshDisplay RefreshIfNecessary RefreshLayout RemoveMessagesByPredicate ResetAllFadeTimes
            ResetSelectingText ScrollByAmount ScrollDown ScrollToBottom ScrollToTop ScrollUp SetFadeDuration
            SetFading SetFont SetFontObject SetIndentedWordWrap SetInsertMode SetJustifyH SetJustifyV
            SetMaxLines SetOnLineRightClickedCallback SetOnScrollChangedCallback SetOnTextCopiedCallback
            SetScrollAllowed SetScrollOffset SetShadowColor SetShadowOffset SetSpacing SetTextColor
            SetTextCopyable SetTimeVisible TransformMessages UnpackageEntry UpdateFading UpdateSelectingText ]],
        Slider = [[
            AbortDrag AddAccessRestrictions AddForbiddenAspects AddRoleset AddSecretAspect AdjustPointsOffset
            CanBeAccessedInContext CanChangeAttribute CanChangeProtectedState CanPropagateMouseClicks
            CanPropagateMouseMotion ClearAllPoints ClearAlphaGradient ClearAttribute ClearAttributes
            ClearParentKey ClearPoint ClearPointsOffset ClearScripts CollapsesLayout CreateAnimationGroup
            CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics
            DesaturateHierarchy Disable DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent Enable
            EnableDrawLayer EnableGamePadButton EnableGamePadStick EnableKeyboard EnableMouse EnableMouseMotion
            EnableMouseWheel ExecuteAttribute FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAttribute GetBottom GetBoundsRect GetCenter GetChildren GetClampRectInsets
            GetDebugName GetDontSavePosition GetEffectiveAlpha GetEffectiveScale
            GetEffectivelyFlattensRenderLayers GetFlattensRenderLayers GetForbiddenAspects GetFrameLevel
            GetFrameStrata GetHeight GetHighestFrameLevel GetHitRectInsets GetHyperlinksEnabled GetID
            GetInheritableForbiddenAspects GetLeft GetMinMaxValues GetName GetNumChildren GetNumPoints
            GetNumRegions GetObeyStepOnDrag GetObjectTable GetObjectType GetOnUpdateMode GetOrientation
            GetParent GetParentKey GetPoint GetPointByName GetPropagateKeyboardInput GetRaisedFrameLevel
            GetRect GetRegions GetResizeBounds GetRight GetRolesetNames GetRoundLayoutToNearestPixel GetScale
            GetScaledRect GetScript GetSize GetSourceLocation GetStepsPerPage GetThumbTexture GetTop GetValue
            GetValueStep GetWidth GetWindow HasAccessConstraints HasAlphaGradient HasAnyAccessRestrictions
            HasAnyForbiddenAspects HasAnySecretAspect HasFixedFrameLevel HasFixedFrameStrata HasScript
            HasSecretAspect HasSecretValues Hide HookScript InterceptStartDrag Intersects IsAnchoringRestricted
            IsAnchoringSecret IsClampedToScreen IsCollapsed IsDragging IsDraggingThumb IsDrawLayerEnabled
            IsEnabled IsEventRegistered IsForbidden IsFrameBuffer IsGamePadButtonEnabled IsGamePadStickEnabled
            IsHighlightLocked IsIgnoringChildrenForBounds IsIgnoringParentAlpha IsIgnoringParentScale
            IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled IsMouseMotionFocus
            IsMouseOver IsMouseWheelEnabled IsMovable IsObjectLoaded IsObjectType IsPreventingSecretValues
            IsProtected IsRectValid IsResizable IsRolesetFiltered IsShown IsToplevel IsUserPlaced
            IsUsingParentLevel IsVisible LockHighlight Lower MouseDown MouseUp Raise RegisterAllEvents
            RegisterEvent RegisterEventCallback RegisterForDrag RegisterUnitEvent RegisterUnitEventCallback
            RemoveRoleset ResizeToBoundsRect RotateTextures SetAllPoints SetAlpha SetAlphaFromBoolean
            SetAlphaGradient SetAttribute SetAttributeNoHandler SetClampRectInsets SetClampedToScreen
            SetClipsChildren SetCollapsesLayout SetDontSavePosition SetDrawLayerEnabled SetEnabled
            SetFixedFrameLevel SetFixedFrameStrata SetFlattensRenderLayers SetForbidden SetFrameLevel
            SetFrameStrata SetHeight SetHighlightLocked SetHitRectInsets SetHyperlinkPropagateToParent
            SetHyperlinksEnabled SetID SetIgnoreParentAlpha SetIgnoreParentScale SetIgnoringChildrenForBounds
            SetIsFrameBuffer SetMinMaxValues SetMouseClickEnabled SetMouseMotionEnabled SetMovable
            SetObeyStepOnDrag SetOnUpdateMode SetOrientation SetParent SetParentKey SetPassThroughButtons
            SetPoint SetPointsOffset SetPropagateKeyboardInput SetPropagateMouseClicks SetPropagateMouseMotion
            SetResizable SetResizeBounds SetRolesets SetRoundLayoutToNearestPixel SetScale SetScript SetShown
            SetSize SetStepsPerPage SetThumbTexture SetToDefaults SetToplevel SetUserPlaced SetUsingParentLevel
            SetValue SetValueStep SetWidth SetWindow ShouldButtonPassThrough Show StartMoving StartSizing
            StopAnimating StopMovingOrSizing UnlockHighlight UnregisterAllEvents UnregisterEvent ]],
        StatusBar = [[
            AbortDrag AddAccessRestrictions AddForbiddenAspects AddRoleset AddSecretAspect AdjustPointsOffset
            CanBeAccessedInContext CanChangeAttribute CanChangeProtectedState CanPropagateMouseClicks
            CanPropagateMouseMotion ClearAllPoints ClearAlphaGradient ClearAttribute ClearAttributes
            ClearParentKey ClearPoint ClearPointsOffset ClearScripts CollapsesLayout CreateAnimationGroup
            CreateFontString CreateLine CreateMaskTexture CreateTexture CreateVectorGraphics
            DesaturateHierarchy DisableDrawLayer DoesClipChildren DoesHyperlinkPropagateToParent
            EnableDrawLayer EnableGamePadButton EnableGamePadStick EnableKeyboard EnableMouse EnableMouseMotion
            EnableMouseWheel ExecuteAttribute FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAttribute GetBottom GetBoundsRect GetCenter GetChildren GetClampRectInsets
            GetDebugName GetDontSavePosition GetEffectiveAlpha GetEffectiveScale
            GetEffectivelyFlattensRenderLayers GetFillStyle GetFlattensRenderLayers GetForbiddenAspects
            GetFrameLevel GetFrameStrata GetHeight GetHighestFrameLevel GetHitRectInsets GetHyperlinksEnabled
            GetID GetInheritableForbiddenAspects GetInterpolatedValue GetLeft GetMinMaxValues GetName
            GetNumChildren GetNumPoints GetNumRegions GetObjectTable GetObjectType GetOnUpdateMode
            GetOrientation GetParent GetParentKey GetPoint GetPointByName GetPropagateKeyboardInput
            GetRaisedFrameLevel GetRect GetRegions GetRenderMode GetResizeBounds GetReverseFill GetRight
            GetRolesetNames GetRotatesTexture GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript
            GetSize GetSourceLocation GetStatusBarColor GetStatusBarDesaturation GetStatusBarTexture
            GetTimerDuration GetTop GetValue GetWidth GetWindow HasAccessConstraints HasAlphaGradient
            HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasFixedFrameLevel
            HasFixedFrameStrata HasScript HasSecretAspect HasSecretValues Hide HookScript InterceptStartDrag
            Intersects IsAnchoringRestricted IsAnchoringSecret IsClampedToScreen IsCollapsed IsDragging
            IsDrawLayerEnabled IsEventRegistered IsForbidden IsFrameBuffer IsGamePadButtonEnabled
            IsGamePadStickEnabled IsHighlightLocked IsIgnoringChildrenForBounds IsIgnoringParentAlpha
            IsIgnoringParentScale IsInterpolating IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled
            IsMouseMotionEnabled IsMouseMotionFocus IsMouseOver IsMouseWheelEnabled IsMovable IsObjectLoaded
            IsObjectType IsPreventingSecretValues IsProtected IsRectValid IsResizable IsRolesetFiltered IsShown
            IsStatusBarDesaturated IsToplevel IsUserPlaced IsUsingParentLevel IsVisible LockHighlight Lower
            MouseDown MouseUp Raise RegisterAllEvents RegisterEvent RegisterEventCallback RegisterForDrag
            RegisterUnitEvent RegisterUnitEventCallback RemoveRoleset ResizeToBoundsRect RotateTextures
            SetAllPoints SetAlpha SetAlphaFromBoolean SetAlphaGradient SetAttribute SetAttributeNoHandler
            SetClampRectInsets SetClampedToScreen SetClipsChildren SetCollapsesLayout SetColorFill
            SetDontSavePosition SetDrawLayerEnabled SetFillStyle SetFixedFrameLevel SetFixedFrameStrata
            SetFlattensRenderLayers SetForbidden SetFrameLevel SetFrameStrata SetHeight SetHighlightLocked
            SetHitRectInsets SetHyperlinkPropagateToParent SetHyperlinksEnabled SetID SetIgnoreParentAlpha
            SetIgnoreParentScale SetIgnoringChildrenForBounds SetIsFrameBuffer SetMinMaxValues
            SetMouseClickEnabled SetMouseMotionEnabled SetMovable SetOnUpdateMode SetOrientation SetParent
            SetParentKey SetPassThroughButtons SetPoint SetPointsOffset SetPropagateKeyboardInput
            SetPropagateMouseClicks SetPropagateMouseMotion SetRenderMode SetResizable SetResizeBounds
            SetReverseFill SetRolesets SetRotatesTexture SetRoundLayoutToNearestPixel SetScale SetScript
            SetShown SetSize SetStatusBarColor SetStatusBarDesaturated SetStatusBarDesaturation
            SetStatusBarTexture SetTimerDuration SetToDefaults SetToTargetValue SetToplevel SetUserPlaced
            SetUsingParentLevel SetValue SetWidth SetWindow ShouldButtonPassThrough Show StartMoving
            StartSizing StopAnimating StopMovingOrSizing UnlockHighlight UnregisterAllEvents UnregisterEvent ]],
        Texture = [[
            AddAccessRestrictions AddForbiddenAspects AddMaskTexture AddSecretAspect AdjustPointsOffset
            CanBeAccessedInContext CanChangeProtectedState CanPropagateMouseClicks CanPropagateMouseMotion
            ClearAllPoints ClearParentKey ClearPoint ClearPointsOffset ClearRadialProgressBar ClearSVG
            ClearScripts ClearTextureSlice ClearVertexOffsets CollapsesLayout CreateAnimationGroup EnableMouse
            EnableMouseMotion EnableMouseWheel FocusEnter FocusExit GetAccessRestrictions GetAlpha
            GetAnimationGroups GetAtlas GetBlendMode GetBottom GetCenter GetDebugName GetDesaturation
            GetDrawLayer GetEffectiveScale GetForbiddenAspects GetHeight GetHorizTile
            GetInheritableForbiddenAspects GetLeft GetMaskTexture GetName GetNumMaskTextures GetNumPoints
            GetObjectTable GetObjectType GetParent GetParentKey GetPoint GetPointByName
            GetRadialProgressBarEndOffset GetRadialProgressBarFeather GetRadialProgressBarPercent
            GetRadialProgressBarReverse GetRadialProgressBarStartOffset GetRect GetRight GetRotation
            GetRoundLayoutToNearestPixel GetScale GetScaledRect GetScript GetSize GetSourceLocation GetTexCoord
            GetTexelSnappingBias GetTexture GetTextureFileID GetTextureFilePath GetTextureSliceMargins
            GetTextureSliceMode GetTop GetVertTile GetVertexColor GetVertexOffset GetWidth HasAccessConstraints
            HasAnyAccessRestrictions HasAnyForbiddenAspects HasAnySecretAspect HasScript HasSecretAspect
            HasSecretValues Hide HookScript Intersects IsAnchoringRestricted IsAnchoringSecret
            IsBlockingLoadRequested IsCollapsed IsDesaturated IsDragging IsForbidden IsIgnoringParentAlpha
            IsIgnoringParentScale IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled IsMouseMotionFocus
            IsMouseOver IsMouseWheelEnabled IsObjectLoaded IsObjectType IsPreventingSecretValues IsProtected
            IsRectValid IsShown IsSnappingToPixelGrid IsVisible MouseDown MouseUp RemoveMaskTexture
            ResetTexCoord SetAllPoints SetAlpha SetAlphaFromBoolean SetAtlas SetBlendMode
            SetBlockingLoadsRequested SetCollapsesLayout SetColorTexture SetDesaturated SetDesaturation
            SetDrawLayer SetForbidden SetGradient SetHeight SetHorizTile SetIgnoreParentAlpha
            SetIgnoreParentScale SetMask SetMouseClickEnabled SetMouseMotionEnabled SetParent SetParentKey
            SetPassThroughButtons SetPoint SetPointsOffset SetPropagateMouseClicks SetPropagateMouseMotion
            SetRadialProgressBarEndOffset SetRadialProgressBarFeather SetRadialProgressBarPercent
            SetRadialProgressBarReverse SetRadialProgressBarStartOffset SetRotation
            SetRoundLayoutToNearestPixel SetSVG SetScale SetScript SetShown SetSize SetSnapToPixelGrid
            SetSpriteSheetCell SetTexCoord SetTexelSnappingBias SetTexture SetTextureSliceMargins
            SetTextureSliceMode SetToDefaults SetVertTile SetVertexColor SetVertexColorFromBoolean
            SetVertexOffset SetWidth ShouldButtonPassThrough Show StopAnimating ]],
    },
    -- The parts and methods each template adds.
    templates = {
        BackdropTemplate = [[
            ApplyBackdrop ClearBackdrop GetBackdrop GetBackdropBorderColor GetBackdropColor GetEdgeSize
            HasBackdropInfo OnBackdropLoaded OnBackdropSizeChanged SetBackdrop SetBackdropBorderColor
            SetBackdropColor SetBorderBlendMode SetupPieceVisuals SetupTextureCoordinates ]],
        ButtonFrameTemplate = [[
            Bg CloseButton EndFocus FocusJumpHint FrameGlow GetFocusFrameGlow GetFocusFrameRoot GetPortrait
            GetTitleText HasPortraitTexture HideFocusJumpHint HideLeftJumpHint HideRightJumpHint Inset
            LeftJumpHint LockInFocus NineSlice PortraitContainer RefreshFocus RightJumpHint SetBorder
            SetFrameLevelsFromBaseLevel SetPortraitAtlasRaw SetPortraitShown SetPortraitTexCoord
            SetPortraitTextureRaw SetPortraitTextureSizeAndOffset SetPortraitToAsset SetPortraitToBag
            SetPortraitToClassIcon SetPortraitToSpecIcon SetPortraitToUnit SetTitle SetTitleColor
            SetTitleFormatted SetTitleMaxLinesAndHeight SetTitleOffsets ShowFocusJumpHint ShowLeftJumpHint
            ShowRightJumpHint StartFocus TitleContainer TopTileStreaks ]],
        CooldownFrameTemplate = [[
            ]],
        InputBoxTemplate = [[
            Left Middle NarrationGetContext NarrationGetDescription NarrationGetName Right
            SetNarrationLabelRegion ]],
        MinimalScrollBar = [[
            Back CallInternalScope CanCursorStepInDirection CanInterpolateScroll CopyDeferredCallbacks Defaults
            Directions DisableControls DoesFrameHaveEvent EnableInternalPriority EnableSnapToInterval Event
            Forward GenerateCallbackEvents GetBackStepper GetCallbackTable GetCallbackTables
            GetCallbacksByEvent GetForwardStepper GetFrameExtent GetIntervalRange GetLower
            GetMutableCallbacksByEvent GetPanExtentPercentage GetPanRepeatDelay GetPanRepeatTime
            GetScrollInterpolator GetScrollPercentage GetThumb GetThumbAnchor GetTrack GetTrackExtent GetUpper
            GetVisibleExtentPercentage GetWheelPanPercentage HasRegistrantsForEvent HasScrollableExtent Init
            InitializeNarration Interpolate IsAtBegin IsAtEnd IsHorizontal IsScrollAllowed IsThumbMouseDown
            OnHide_Intrinsic OnLoad OnLoad_Intrinsic OnMouseWheel OnShow_Intrinsic OnSizeChanged_Intrinsic
            OnStepperMouseDown OnThumbMouseDown OnTrackMouseDown ReconcileDeferredCallbacks RegisterCallback
            RegisterCallbackWithHandle ScrollDecrease ScrollInDirection ScrollIncrease ScrollPageInDirection
            ScrollStepInDirection ScrollToBegin ScrollToEnd ScrollWheelInDirection SecureInsertEvent
            SelectCursorComponent SelectPointComponent SetFrameExtent SetHideIfUnscrollable
            SetHideTrackIfThumbExceedsTrack SetHorizontal SetInterpolateScroll SetPanExtentPercentage
            SetScrollAllowed SetScrollPercentage SetScrollPercentageInternal SetThumbExtent
            SetUndefinedEventsAllowed SetVisibleExtentPercentage Track TriggerEvent UnregisterCallback
            UnregisterEvents UnregisterEventsByEventTable UnregisterUpdate Update callbackTables
            deferredCallbacks executingEvents onButtonMouseUp scrollInternal ]],
        UICheckButtonTemplate = [[
            Text text ]],
        UIPanelButtonTemplate = [[
            FitToText GetDisabledTooltip Left Middle OnEnter OnLeave Right SetDisabledState SetDisabledTooltip
            SetTextToFit Text ]],
        UIPanelCloseButton = [[
            NarrationGetName ]],
        UIPanelScrollFrameTemplate = [[
            ScrollBar ]],
        UIRadioButtonTemplate = [[
            text ]],
        WowScrollBoxList = [[
            ApplyEdgeFade CalculateEdgeFade CalculatePanExtentPercentage CalculateScrollPercentage
            CanInterpolateScroll ClearEdgeFade ContainsElementDataByPredicate CopyDeferredCallbacks Defaults
            Directions DoesFrameHaveEvent DragDelegate EnableSnapToInterval EnumerateDataProvider
            EnumerateDataProviderEntireRange EnumerateFrames Event FindByPredicate FindElementData
            FindElementDataByPredicate FindElementDataIndex FindElementDataIndexByPredicate FindFrame
            FindFrameByPredicate FindFrameElementDataIndex Flush FlushDataProvider ForEachElementData
            ForEachFrame FullUpdate FullUpdateInternal GenerateCallbackEvents GetBottomPadding GetCallbackTable
            GetCallbackTables GetCallbacksByEvent GetDataIndexBegin GetDataIndexEnd GetDataProvider
            GetDataProviderSize GetDerivedExtent GetDerivedScrollOffset GetDerivedScrollRange GetElementExtent
            GetExtent GetExtentPadding GetExtentUntil GetFrameCount GetFrameExtent GetFrames GetIntervalRange
            GetLeftPadding GetLower GetLowerPadding GetLowerShadowTexture GetMutableCallbacksByEvent GetPadding
            GetPanExtent GetPanExtentPercentage GetRightPadding GetScrollInterpolator GetScrollPercentage
            GetScrollTarget GetTopPadding GetUpper GetUpperPadding GetUpperShadowTexture GetView
            GetVisibleExtent GetVisibleExtentPercentage GetWheelPanPercentage HasDataProvider HasEdgeFade
            HasRegistrantsForEvent HasScrollableExtent HasView Init Interpolate IsAcquireLocked
            IsAlignmentOverlapIgnored IsAtBegin IsAtEnd IsHorizontal IsScrollAllowed IsScrollToDataIndexSafe
            IsUpdateLocked IsVirtualized Layout OnLoad OnMouseWheel OnScrollTargetSizeChanged OnSizeChanged
            OnViewAcquiredFrame OnViewDataChanged OnViewDataProviderReassigned OnViewInitializedFrame
            OnViewReleasedFrame Rebuild RecalculateDerivedExtent ReconcileDeferredCallbacks RegisterCallback
            RegisterCallbackWithHandle ReinitializeFrames RemoveDataProvider ReverseEnumerateDataProvider
            ReverseEnumerateDataProviderEntireRange ReverseForEachElementData ReverseForEachFrame
            SanitizeAlignment ScrollDecrease ScrollInDirection ScrollIncrease ScrollTarget ScrollToBegin
            ScrollToElementData ScrollToElementDataByPredicate ScrollToElementDataIndex ScrollToEnd
            ScrollToFrame ScrollToNearest ScrollToNearestByPredicate ScrollToOffset
            ScrollToOffsetWithAdjustment SecureInsertEvent SelectCursorComponent SelectPointComponent
            SetAlignmentOverlapIgnored SetDataProvider SetEdgeFadeLength SetFrameExtent SetHorizontal
            SetInterpolateScroll SetLowerShadowAtlas SetPadding SetPanExtent SetPanExtentPercentage
            SetScrollAllowed SetScrollPercentage SetScrollPercentageInternal SetScrollTargetOffset
            SetShadowsFrameLevel SetShadowsScale SetShadowsShown SetUndefinedEventsAllowed SetUpdateLocked
            SetUpperShadowAtlas SetUseShadowsForEdgeFade SetView Shadows ShouldUseShadowsForEdgeFade
            TriggerEvent UnregisterCallback UnregisterEvents UnregisterEventsByEventTable Update callbackTables
            deferredCallbacks executingEvents scrollInternal ]],
    },
}
