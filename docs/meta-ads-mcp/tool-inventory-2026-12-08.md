# Meta Ads MCP — tool inventory (captured 2026-12-08)

Captured from the live meta-ads server for the account owner's sign-in (119 tools). Schemas change; re-check with a tools listing before relying on a detail.

All 119 `meta-ads` tools loaded in one search, so the inventory below is complete. One tool description came back cut off: `ads_create_creative` stopped partway through its "Optional fields" text, but its full parameter list loaded, so its parameters below are complete.

**Fields that appear on (almost) every tool and are left out below:** `client_conversation_id` (required on every call, a 20-character random ID), `client_model`, `advertiser_job` (enum: `report_measure_or_look_up`, `assess_and_optimize_performance`, `explain_poor_results`, `fix_ads_not_running`, `create_and_launch_new_ads`, `update_existing_campaigns`, `plan_future_campaigns`, `creative_insights_and_ideas`, `set_up_and_fix_ad_account`, `get_started_and_learn`, `other`), `advertiser_request`, `scheduled_task_run`, and on read tools `after_answer_offer_report` (do not send). Budgets are always in the account currency's smallest unit (cents for USD).

---

## READ-ONLY TOOLS

### Accounts, pages, identity
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_get_ad_accounts` | List the ad accounts you can access: queryable flag, owning business, MCP enabled | — | `cursor`, `limit`, `show_suggested_actions` |
| `ads_get_ad_account_pages` | Pages that have run ads from an account, with lead-form terms status | `ad_account_id` | `cursor`, `limit` |
| `ads_get_user_pages` | Pages you can create ads for | — | `cursor`, `limit` |
| `ads_get_pages_for_business` | Pages owned by a business | `business_id` | `cursor`, `limit` |
| `ads_get_ig_accounts` | Instagram accounts linked to an ad account (with paired `page_id`) | `ad_account_id` | `cursor`, `limit` |
| `ads_get_ig_media` | Instagram posts, reels and stories that can be promoted | `ad_account_id`, `ig_account_id` | `filters` (JSON): `date_range`; `media_type` IMAGE/VIDEO/CAROUSEL_ALBUM; `product_type` FEED/STORY/REELS; `cursor`, `limit` (max 25) |
| `ads_get_whatsapp_accounts` | WhatsApp numbers linked to a Page | `ad_account_id`, `page_id` | — |
| `ads_account_get_activity_logs` | Change history (who changed budget, status, etc.) | `ad_account_id` | `start_time`, `end_time`, `event_category` (account, ad, ad_set, audience, bid, budget, campaign, date, status, targeting, ad_keywords), `object_id`, `user_id`, `limit` (max 1000), `cursor` |

### Entities, metrics, reporting
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_get_ad_entities` | Read campaigns, ad sets and ads (live or draft) with metrics, filters, breakdowns | `ad_account_id` | `level` (ad_account/account, campaign, adset, ad), `fields`, `filtering`, `sort` (`<field>_ascending/_descending`), `breakdowns`, `date_preset` (today, yesterday, this_month, last_month, this_quarter, maximum, data_maximum, last_3d/7d/14d/28d/30d/90d, last_week_mon_sun, last_week_sun_sat, last_quarter, last_year, this_week_mon_today, this_week_sun_today, this_year), `time_range`, `time_increment` (string "1"–"90", "monthly", "all_days"), `action_attribution_windows` (default, 1d_click, 7d_click, 28d_click, 1d_view, 1d_ev, skan_view, skan_click, incrementality, custom), `object_ids`, `object_state` (live/draft), `reporting_purpose`, `limit` (≤5000), `cursor`, `include_additional_context` |
| `ads_get_field_context` | Look up field metadata: names, aliases, levels, filter operators, enum values | — | `field_names` |
| `ads_get_errors` | Errors that block delivery or publishing | `entity_ids` | `limit` |
| `ads_get_opportunity_score` | Account-level opportunity score (0–100) and recommendations | `ad_account_id` | `include_history`, `include_history_reasons`, `date_preset`, `time_range`, `tool_version_hash` (send the fixed value it specifies) |
| `ads_insights_advertiser_context` | Business context and marketing funnel overview | `ad_account_id` | `date_preset` / `date_from` + `date_to`, `entity_ids` |
| `ads_insights_anomaly_signal` | Unusual spikes, drops and patterns | `ad_account_id` | `entity_ids` |
| `ads_insights_auction_ranking_benchmarks` | Auction competitiveness and overlap | `ad_account_id` | dates, `entity_ids` |
| `ads_insights_industry_benchmark` | Ad sets compared with industry benchmarks | `ad_account_id` | `analysis_metric` (CPR, RESULT, CPC, CTR, ROAS, CPM, CVR), `cas_segment`, `optimization_goal_override`, `sub_vertical`, `conversation_intent`, `conversation_topic`, dates, `entity_ids` |
| `ads_insights_performance_trend` | Full-history trend for key metrics (no date range accepted) | `ad_account_id` | `analysis_level` (AD, ADSET), `analysis_metric` (CPC, CPM, CPR, ROAS, CTR, CVR, REACH), `entity_ids`, `hide_ui` |
| `ads_insights_performance_vs_peers` | Ad set percentiles against similar advertisers (max 5 ad sets per call) | `ad_account_id` | `analysis_metric` (CPR, CTR, CPM, CPC, ROAS), dates, `entity_ids` |
| `ads_library_search` | Search the public Ad Library | — (needs one of `search_terms`, `page_ids`, `countries`) | `ad_active_status` (ALL, ACTIVE, INACTIVE), `ad_type` (ALL, POLITICAL_AND_ISSUE_ADS, HOUSING_ADS, EMPLOYMENT_ADS, CREDIT_ADS), `limit` (max 50) |
| `ads_get_help_article` | Search Meta help center articles | `search_query` | — |
| `ads_get_async_result` | Collect the result of an async job | `job_id` | — |

### Creatives and media
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_get_creatives` | Read creatives by ID or list them for an account | `ad_account_id` or `creative_ids` | `fields` (incl. `object_story_spec`, `asset_feed_spec`, `url_tags`, `degrees_of_freedom_spec`, `media_sourcing_spec`, `advantage_plus_creative_enhancements`, `video_id`, `image_hash`), `limit`, `cursor` |
| `ads_get_creative_ads` | Ads that use a given creative | `creative_id` | `limit`, `cursor` |
| `ads_get_ad_images` | List account images, or look them up by hash | `ad_account_id` | `hashes`, `name`, `fields` (incl. opt-in `download_url`), `limit`, `cursor` |
| `ads_get_ad_videos` | List account videos, or look them up by ID (includes processing status) | `ad_account_id` | `video_ids`, `title`, `fields` (incl. `status`, `length`, opt-in `download_hd_url`), `limit`, `cursor` |
| `ads_get_ad_preview` | Render an ad or creative preview; returns `preview_url` | `ad_id` or `creative_id` | `ad_format` (DESKTOP_FEED_STANDARD, MOBILE_FEED_STANDARD, INSTAGRAM_STANDARD, INSTAGRAM_STORY, INSTAGRAM_REELS, RIGHT_COLUMN_STANDARD, FACEBOOK_REELS_MOBILE, MESSENGER_MOBILE_INBOX_MEDIA, MESSENGER_MOBILE_STORY_MEDIA, THREADS_STREAM), `creative_feature` |
| `ads_get_ad_preview_screenshot` | Internal screenshot capture for the preview card; not for model use | `screenshot_token` | — |

### Audiences, pixels and datasets
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_get_ad_account_custom_audiences` | List custom audiences | `ad_account_id` | `subtype_filter` (CUSTOM, WEBSITE, LOOKALIKE, APP, ENGAGEMENT, OFFLINE_CONVERSION), `limit`, `cursor` |
| `ads_get_custom_audience` | One audience's details | `custom_audience_id` | — |
| `ads_get_custom_audience_adsets` | Ad sets that use an audience | `custom_audience_id` | `limit` |
| `ads_get_datasets` | List pixels and datasets | — (`business_id` or `ad_account_id`) | `limit`, `cursor` |
| `ads_get_dataset_details` | Pixel setup and configuration | `dataset_id` | — |
| `ads_get_dataset_quality` | Event match quality, match-key coverage, freshness | `dataset_id` | `query_type` (crm, custom_attribution, offline, web) |
| `ads_get_dataset_stats` | Event volume (last 28 days at most) | `dataset_id` | `aggregation` (event, device_type, event_source, url, host, event_total_counts), `event_name`, `event_source` (WEB_ONLY, SERVER_ONLY), `granularity` (hour, day), `start_time`, `end_time` (Unix seconds) |
| `ads_get_customconversions` | List custom conversions | `ad_account_id` | `dataset_id`, `limit`, `cursor` |
| `ads_pixel_event_read` | Read pixel event rules | `items[{pixel_id}]` | `event_rule_id`, `event_type`, `partial` |
| `ads_pixel_parameter_read` | Read pixel parameter extractors | `items[{pixel_id}]` | `parameter_id`, `domain_uri`, `event_type`, `partial` |

### Experiments
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_experiment_check_eligibility` | Check eligibility for A/B tests and lift studies | `ad_account_id` | `ad_entity_ids` |
| `ads_experiment_list_tests` | Tests and studies tied to an account or entity | — (`ad_account_id` or `ad_entity_id`) | `study_type` (lift, split_test, creative_testing, all), `include_finished`, `limit` |
| `ads_experiment_abtest_get_test` | One A/B test's setup and winner | `study_id` | `ad_account_id` |
| `ads_experiment_lift_get_test` | One lift study's results | `study_id` | — |

### Catalog (read)
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_catalog_get_businesses` | Businesses you can access | — | `business_name`, `limit`, `cursor` |
| `ads_catalog_list_catalogs` | Catalogs (all, by business, by ad account, or one) | — | `entity_id`, `name`, `limit`, `cursor` |
| `ads_catalog_list_dpa_eligible_catalogs` | Catalogs eligible for dynamic/Advantage+ catalog ads, ranked | `ad_account_id` | `ad_format` (A_PLUS_CA, PE), `ad_url`, `pixel_id`, `page_id`, `include_health_signals` |
| `ads_catalog_list_products` | Browse or search products | `entity_id` | `filter`, `error_type`, `fields` (incl. image/video fields), `top_products` (all, missing_video), `view` (items, product_groups), `limit`, `cursor` |
| `ads_catalog_list_product_sets` | Product sets | `entity_id` | `name`, `limit`, `cursor` |
| `ads_catalog_list_product_feeds` | Product feeds | `entity_id` | `fields`, `limit` (≤25), `cursor` |
| `ads_catalog_get_data_sources` | Every source feeding a catalog | `catalog_id` | `limit`, `cursor` |
| `ads_catalog_get_feed_rules` | Feed transformation rules | `product_feed_id` | `limit`, `cursor` |
| `ads_catalog_get_product_feed_upload_sessions` | Feed upload history and errors | `product_feed_id` | `upload_session_id`, `include_samples`, `error_limit`, `error_cursor`, `limit`, `cursor` |
| `ads_catalog_get_diagnostics` | Catalog item-quality and policy issues | `catalog_id` | `severity` (must_fix, opportunity, should_fix), `affected_channel` (da, ig_onsite_shopping, ig_product_tagging, marketplace, marketplace_shops, mini_shops, shops, universal_checkout, whatsapp), `product_set_id`, `limit`, `cursor` |
| `ads_catalog_get_dynamic_ads_health` | Dynamic ads health checks | — (one of `catalog_id`, `product_set_id`, `ad_id`, `ad_set_id`) | `ad_creation_use_case`, `include_catalog_health`, `checks`, `with_issue_only` |
| `ads_catalog_list_partner_integrations` | Shopify / WooCommerce etc. connection health | `entity_id` | `limit`, `cursor` |
| `ads_catalog_event_source_get` | Pixels connected to a catalog | `catalog_id` | `limit` |
| `ads_catalog_event_source_get_catalogs` | Catalogs connected to a pixel, with match rates | `event_source_id` | `include_match_rates`, `event_name`, `limit`, `cursor` |
| `ads_catalog_event_source_get_health` | Pixel–catalog match rate and setup issues | `catalog_id` | `event_source_id`, `limit` |
| `ads_catalog_event_source_get_recommendations` | Which pixel to connect to a catalog | `catalog_id` | — |
| `ads_catalog_list_guidance` | Meta's guidance for catalog video creation | `guidance` (video_creation, video_creation_genai, video_creation_pvc) | — |
| `ads_catalog_list_image_templates` | Catalog image templates (frames, badges) | `catalog_id` | `limit`, `cursor` |
| `ads_catalog_list_video_templates` | Product video templates and generation status | `product_set_id` | `source` (catalog, meta), `template_id`, `preview_run_id`, `limit`, `cursor` |
| `ads_catalog_list_video_template_assets` | Media library for video templates | `catalog_id`, `library_type` (audio, background, overlay), `source` (catalog, meta_library) | `category`, `scene` (intro, slideshow, outro), `limit`, `cursor` |

### Permissions (read)
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_permission_list_business_users` | Business roster: people, system users or partner businesses | `business_id` | `user_type` (EMPLOYEE, SYSTEM_USER, AGENCY), `search`, `limit`, `cursor` |
| `ads_permission_list_assigned_users` | Who has access to a catalog | `asset_id` | `user_id`, `user_type` (EMPLOYEE, SYSTEM_USER, AGENCY), `business_id`, `search`, `limit`, `cursor` |
| `ads_permission_list_assigned_assets` | Catalogs assigned to a person or partner | `business_id`, `recipient_id` | `search`, `limit`, `cursor` |

### Other
| Tool | Purpose | Required |
|---|---|---|
| `offer_report` | Offers a scheduled weekly report after an analysis (creates nothing) | `ad_account_ids` |
| `ads_log_ui_interaction` | Internal UI telemetry; not for model use | `interaction_type`, `tool_name` |

---

## WRITE TOOLS

### Create campaigns, ad sets and ads
**`ads_create_campaign`**: creates a campaign. It is staged as a DRAFT because draft mode is on for this account.
- **Required:** `ad_account_id`, `campaign_name`, `objective`, `buying_type`
- **`objective`:** OUTCOME_AWARENESS, OUTCOME_TRAFFIC, OUTCOME_ENGAGEMENT, OUTCOME_LEADS, OUTCOME_SALES, OUTCOME_APP_PROMOTION. Legacy objectives are rejected.
- **`buying_type`:** AUCTION, RESERVED
- **Campaign budget (CBO):** `campaign_daily_budget` or `campaign_lifetime_budget`, plus `campaign_bid_strategy` (LOWEST_COST_WITHOUT_CAP default, LOWEST_COST_WITH_BID_CAP, COST_CAP, LOWEST_COST_WITH_MIN_ROAS). Leave all three unset for ad-set budgets (ABO).
- **Other optional:** `campaign_spend_cap`, `campaign_start_time`, `campaign_stop_time`, `special_ad_categories` (NONE, EMPLOYMENT, HOUSING, FINANCIAL_PRODUCTS_SERVICES, ISSUES_ELECTIONS_POLITICS, ONLINE_GAMBLING_AND_GAMING), `special_ad_category_country`, `promoted_object`, `product_set_id`, `campaign_optimization_type` (NONE, ICO_ONLY), `budget_schedule_specs`, `is_skadnetwork_attribution`, `source_campaign_id`, `adlabels`, `hide_ui`

**`ads_create_ad_set`**: creates an ad set under a campaign (PAUSED, or DRAFT in draft mode).
- **Required:** `ad_account_id`, `campaign_id`, `ad_set_name`, `billing_event`, `optimization_goal`, `targeting`
- **`billing_event`:** APP_INSTALLS, CLICKS, COMPLETED_VIDEO_VIEWS, IMPRESSIONS (valid for every goal), LINK_CLICKS, LISTING_INTERACTION, OFFER_CLAIMS, PAGE_LIKES, POST_ENGAGEMENT, PURCHASE, SIX_SECOND_VIDEO_VIEWS, THRUPLAY, TWO_SECOND_CONTINUOUS_VIDEO_VIEWS, VIDEO_VIEWS
- **`optimization_goal`:** REACH, IMPRESSIONS, LINK_CLICKS, LANDING_PAGE_VIEWS, ENGAGED_PAGE_VIEWS, POST_ENGAGEMENT, PAGE_LIKES, EVENT_RESPONSES, OFFSITE_CONVERSIONS, VALUE, LEAD_GENERATION, QUALITY_LEAD, CONVERSATIONS, MESSAGING_PURCHASE_CONVERSION, QUALITY_CALL, MEANINGFUL_CALL_ATTEMPT, APP_INSTALLS, THRUPLAY, TWO_SECOND_CONTINUOUS_VIDEO_VIEWS, VISIT_INSTAGRAM_PROFILE, PROFILE_VISIT, PROFILE_AND_PAGE_ENGAGEMENT, REMINDERS_SET, AD_RECALL_LIFT
- **`destination_type`:** WEBSITE, APP, MESSENGER, INSTAGRAM_DIRECT, WHATSAPP, PHONE_CALL, ON_AD, ON_EVENT, ON_PAGE, ON_POST, ON_VIDEO, INSTAGRAM_PROFILE, FACEBOOK_PAGE, INSTAGRAM_PROFILE_AND_FACEBOOK_PAGE, LEAD_FORM_MESSENGER, plus the messaging bundles MESSAGING_MESSENGER_WHATSAPP, MESSAGING_INSTAGRAM_DIRECT_MESSENGER, MESSAGING_INSTAGRAM_DIRECT_WHATSAPP, MESSAGING_INSTAGRAM_DIRECT_MESSENGER_WHATSAPP
- **Budget and bidding (only when the campaign has no budget):** `daily_budget` or `lifetime_budget`, `bid_strategy` (LOWEST_COST_WITHOUT_CAP, LOWEST_COST_WITH_BID_CAP, COST_CAP, LOWEST_COST_WITH_MIN_ROAS), `bid_amount`, `bid_constraints` (`roas_average_floor`), `daily_spend_cap`, `lifetime_spend_cap`, `daily_min_spend_target`, `lifetime_min_spend_target`
- **Optional, grouped:**
  - Schedule: `start_time`, `end_time`, `adset_schedule`, `pacing_type` (standard, day_parting, no_pacing)
  - Tracking and conversions: `promoted_object` (pixel_id + custom_event_type, custom_conversion_id, page_id, application_id), `attribution_spec`, `is_incremental_attribution_enabled`
  - Audience: `advantage_audience_off_reason` (ADVERTISER_REQUESTED_OFF, HARD_AGE_REQUIREMENT, CUSTOM_AUDIENCE_ONLY, ADVANTAGE_AUDIENCE_UNAVAILABLE), `saved_audience_id`
  - Placement and frequency: `placement`, `placement_soft_opt_out`, `frequency_control_specs`
  - Creative and leads: `is_dynamic_creative`, `lead_volume_confirmed`
  - Regulatory: `dsa_beneficiary`, `dsa_payor`, `regional_regulation_identities`, `regional_regulated_categories`
  - Other: `cost_bidding_mode` (VOLUME_FOCUSED, BALANCED, COST_FOCUSED), `source_adset_id`, about 40 more advanced fields
- **Placements:** set inside `targeting` with `publisher_platforms` plus `facebook_positions` / `instagram_positions` / etc. Leave them out for Advantage+ placements.

**`ads_create_ad`**: creates an ad under an ad set (PAUSED, or DRAFT in draft mode). The ad has no status input.
- **Required:** `ad_account_id`, `ad_set_id`, `ad_name`
- **`creative` (JSON):** exactly one of `creative_id`, `object_story_id`, `object_story_spec` (must include `page_id` plus one of link_data / video_data / photo_data / template_data), `source_instagram_media_id`, or `asset_feed_spec`
  - Media references inside it: `image_hash`, `image_url`, or `video_id`. The video must be "ready", and `video_data` needs a thumbnail.
- **Optional:** `source_ad_id` (copy an ad), `tracking_specs`, `conversion_domain`, `adset_spec`, `ad_schedule_start_time`, `ad_schedule_end_time`, `bid_amount`, `adlabels`, `hide_ui`

**`ads_create_creative`**: builds a creative.
- **Required:** `ad_account_id`. Per format:
  - Image: `page_id`, `link_url`, and `image_hash` or `image_url`
  - Video: `page_id`, `video_id`; thumbnail optional via `image_hash` / `image_url`
- **Formats:**
  - Single image, single video
  - Placement-customized media (`placement_customizations`, 2–10 entries, each with `image_hash` / `image_url` / `video_id` plus `publisher_platforms` and positions; exactly one fallback entry). `placement_videos` is the older video-only version.
  - Multi-media pool (`multi_media`, 2–10 images and/or videos)
  - Static carousel (`cards`, 2–10; image or video cards)
  - Catalog carousel (`product_set_id`, `image_template_id`)
  - Boosted Page post (`object_story_id`), Instagram post (`source_instagram_media_id` + `instagram_user_id`)
  - Partnership ads: `facebook_partnership_ad` (`ad_format` 1, 2 or 3) and `instagram_partnership_ad`
  - Product Extensions (`objective` OUTCOME_SALES with `conversion_location` PIXEL, or OUTCOME_TRAFFIC with WEBSITE; plus `product_extensions_product_set_id`)
- **Copy:** `message` / `primary_texts` (1–5), `headline` / `headlines`, `description` / `descriptions`, `display_link`, `url_tags`
- **`call_to_action_type`:** about 60 values, e.g. SHOP_NOW, BUY_NOW, LEARN_MORE, SIGN_UP, BOOK_NOW, CONTACT_US, MESSAGE_PAGE, WHATSAPP_MESSAGE, INSTALL_APP, WATCH_MORE, NO_BUTTON. Phone-call CTAs are not supported.
- **Platform positions (placement customizations):**
  - facebook: feed, story, facebook_reels, marketplace, instream_video, right_hand_column
  - instagram: stream, story, reels, explore, explore_home, profile_feed, profile_reels, ig_search, reels_overlay, shop
  - messenger: sponsored_messages, messenger_home, story, marketing_messages
  - audience_network: classic, instream_video, rewarded_video, ctv_instream_video
  - threads: threads_stream
  - whatsapp: status, marketing_messages, channel, smb_marketing_messages
  - oculus: platform only
- **Other optional:**
  - Advantage+: `advantage_plus_creative`, `advantage_plus_creative_features`, `degrees_of_freedom_spec`
  - Messaging: `messaging_destination_type`, `message_template`, `message_extensions`
  - Other: `lead_gen_form_id`, `instagram_user_id`, `self_ai_disclosure` (OPT_IN, OPT_OUT), `name`

**`ads_boost_ig_post`**: boosts an Instagram post into a full campaign, ad set and ad. Run it first with `confirmed=false` to get a plan, then with `true` to create. Everything is created PAUSED.
- **Required:** `ad_account_id`, `ig_account_id`; plus `ig_media_id` or `ad_code`
- **Optional:**
  - `objective`: the six OUTCOME_* values
  - `destination_type`: INSTAGRAM_PROFILE, ON_POST, ON_VIDEO, UNDEFINED, WEBSITE, ON_AD, INSTAGRAM_DIRECT, MESSENGER, WHATSAPP
  - `optimization_goal`: VISIT_INSTAGRAM_PROFILE, LINK_CLICKS, POST_ENGAGEMENT, THRUPLAY, CONVERSATIONS, LEAD_GENERATION, OFFSITE_CONVERSIONS, REACH, IMPRESSIONS, LANDING_PAGE_VIEWS, APP_INSTALLS, QUALITY_CALL, PROFILE_AND_PAGE_ENGAGEMENT
  - Bidding: `billing_event` (IMPRESSIONS, LINK_CLICKS, POST_ENGAGEMENT, VIDEO_VIEWS), `bid_strategy`, `bid_amount`, `buying_type` (AUCTION, RESERVED)
  - Budget and schedule: `daily_budget` / `lifetime_budget`, `campaign_daily_budget` / `campaign_lifetime_budget`, `campaign_bid_strategy`, `duration_days`, `start_time`, `end_time`
  - Targeting and tracking: `targeting`, `promoted_object`, `special_ad_categories`, `url_tags`, `sponsor_id`
  - CTA: `call_to_action_type` (LEARN_MORE, SHOP_NOW, WATCH_MORE, CONTACT_US, BOOK_NOW, SIGN_UP, SEE_DETAILS, VIEW_INSTAGRAM_PROFILE, INSTAGRAM_MESSAGE, WHATSAPP_MESSAGE, MESSAGE_PAGE), `call_to_action_value`
- **Defaults:** about $5/day for 6 days, OUTCOME_TRAFFIC, US targeting

**`ads_duplicate_entity`**: copies campaigns, ad sets or ads.
- **Required:** `ad_account_id`, `entity_type` (campaign, ad_set, ad), `copy_requests[{entity_id, copy_count, destination_parent_id}]` (50 copies total at most)
- **Optional:** `name`

### Update, activate, pause, delete
**`ads_update_entity`**: edits a campaign, ad set or ad.
- **Required:** `ad_account_id`, `entity_id`, `entity_type` (campaign, ad_set, ad)
- **`fields`** (JSON) takes Ads API names: `name`, `daily_budget`, `lifetime_budget`, `bid_strategy`, `spend_cap`, `start_time`, `stop_time`, `targeting`, `status` (PAUSED, ARCHIVED, DELETED; ACTIVE is not allowed here), `regional_regulation_identities`, and on ads `advantage_plus_creative_defaults` (ON, OFF), `advantage_plus_creative_features`, `advantage_plus_creative_opt_out_features`
- **Optional:** `advantage_audience_off_reason`, `discard_draft_changes` + `confirmation_token`, `hide_ui`
- **Limits:** a live ad's creative cannot be changed (a draft ad's can), and an entity cannot be moved to a different parent.

**`ads_activate_entity`**: sets a live entity to ACTIVE, or publishes staged draft changes.
- **Required:** `ad_account_id`, `entity_id`, `entity_type` (campaign, ad_set, ad)
- **Optional:** `object_ids`, `publish_as_active`, `allow_partial_publish`, `ignore_validation_errors`
- **Note:** a parent does not activate its children. Activate top-down: campaign, then ad sets, then ads.

### Media upload and editing
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_creative_upload_media` | Preferred upload tool: images and videos into an ad account | `ad_account_id`, `upload_source` (LOCAL_FILE, URL) | `media_type` (IMAGE, VIDEO), `media_url`, `name`, `media_creation_source` (HATCH_ADVERTISER_MEDIA, HATCH_GENERATED_MEDIA, HATCH_UNKNOWN_PROVENANCE) |
| `ads_create_upload_url` | Short-lived upload URL; you upload the file yourself with curl | `file_name`, `mime_type` (image/jpeg, image/png, image/gif, video/mp4, video/quicktime), `file_size` | `ad_account_id` (leave out for catalog product videos) |
| `ads_finalize_upload` | Turns a completed upload into an image hash or a `video_id` | `ad_account_id`, `completion_token` | — |
| `ads_creative_upload_local_image` | Upload step used by the interactive upload app | `ad_account_id`, `image_name`, `mime_type`, `file_size`, `image_sha256` | `media_kind` (image, video) |
| `ads_finalize_local_ad_image_upload` | Finalizes an upload from the interactive app | `ad_account_id`, `completion_token` | — |
| `ads_delete_local_ad_image` | Deletes an uploaded image | `ad_account_id`, `image_hash` | — |
| `ads_creative_create_image_variations` | AI variations generated from a seed image hash | `ad_account_id`, `seed_image_hash` | `num_images` (1–10), `prompt_text`, `background_generation`, `ad_id` |
| `ads_creative_update_image_elements` | AI edit of one image (swap background, remove an object or text) | `ad_account_id`, `image_hash`, `prompt_text` | `num_images` (1–5), `ad_id` |
| `ads_creative_update` | Rename a creative or change its labels (content cannot be edited) | `creative_id` | `name`, `status` (ACTIVE only), `adlabels`, `adlabels_operation` (set, add, remove) |
| `ads_creative_delete` | Deletes a creative that no ad is using | `creative_id` | `ad_account_id` |

### Audiences
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_create_custom_audience` | Create a custom audience | `ad_account_id`, `name`, `subtype` (CUSTOM, WEBSITE, ENGAGEMENT, MOBILE_APP, LOOKALIKE) | `rule` (JSON string), `customer_file_source` (USER_PROVIDED_ONLY, PARTNER_PROVIDED_ONLY, BOTH_USER_AND_PARTNER_PROVIDED), `origin_audience_id`, `lookalike_ratio` (0.01–0.20), `retention_days`, `is_value_based`, `prefill`, `audience_labels`, `description` |
| `ads_update_custom_audience` | Edit an audience's name, description, rule or labels | `custom_audience_id` | `name`, `description`, `rule`, `audience_labels` |
| `ads_delete_custom_audience` | Permanently deletes an audience; ad sets using it are paused | `custom_audience_id` | — |

### Pixels and datasets
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_dataset_create` | Create a Meta Pixel | `ad_account_id`, `name` | — |
| `ads_dataset_update_automatic_matching` | Turn automatic advanced matching on or off | `dataset_id` | `enable_automatic_matching`, `automatic_matching_fields` (em, fn, ln, ph, ge, zp, ct, st, country, db, external_id) |
| `ads_pixel_event_create` | Create event rules (start INACTIVE) | `items[{pixel_id, event_type, rule_type (TOKENIZED_BUTTON_TEXT, URL), match_value, domain_uri}]` | `operator`, `parameters[]`, `partial`. `event_type` is one of 17 standard events: AddPaymentInfo, AddToCart, AddToWishlist, CompleteRegistration, Contact, CustomizeProduct, Donate, FindLocation, InitiateCheckout, Lead, Purchase, Schedule, Search, StartTrial, SubmitApplication, Subscribe, ViewContent |
| `ads_pixel_event_update` | Set event rule status | `items[{event_rule_id, status (ACTIVE, INACTIVE)}]` | `partial` |
| `ads_pixel_event_delete` | Delete event rules | `items[{event_rule_id}]` | `partial` |
| `ads_pixel_parameter_create` | Create parameter extractors | `items[{pixel_id, domain_uri, event_type, extractor_type (CSS, CONSTANT_VALUE)}]` | `extractor_config_json`, `event_rule_id`, `partial` |
| `ads_pixel_parameter_update` | Edit parameter extractors | `items[{parameter_id}]` | Any of the create fields |
| `ads_pixel_parameter_delete` | Delete parameter extractors | `items[{parameter_id}]` | `partial` |

### Experiments
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_experiment_abtest_create_test` | Create an A/B test | `ad_account_id`, `cells[{name, ad_entity_ids}]` (2 or more) | `test_name`, `start_time`, `end_time` (YYYY-MM-DD), `primary_kpi`, `secondary_kpis`, `budget_percentage` |
| `ads_experiment_abtest_update_test` | Edit, end or cancel an A/B test | `study_id`, `action` (cancel, end_test_now, update) | `test_name`, `start_time`, `end_time`, `reason` |
| `ads_experiment_lift_create_test` | Create a conversion lift study | `ad_account_id` | `study_name`, `start_time`, `end_time` (at least 5 days) |

### Catalog (write)
| Tool | Purpose | Required | Notable optional |
|---|---|---|---|
| `ads_catalog_create` | Create a catalog, optionally with initial products | `business_id`, `catalog_name` | `feed_url`, `items`, `feed_file_content` + `feed_file_name`, `feed_file_type`, `schedule`, `vertical`, `feed_username` / `feed_password`, `update_only` |
| `ads_catalog_update_catalog` | Rename a catalog or set up / test its checkout URL | `catalog_id` | `name`, `setup_checkout_url`, `checkout_base_url`, `checkout_url_test_only`, `checkout_url_format` (static_query_params, shopify), `checkout_country`, `checkout_validation_result_id`, `test_cart_products`, `test_cart_coupon` |
| `ads_catalog_product_create` | Create or upsert products (≤25 per call) | `catalog_id`, `items[{retailer_id, name}]` | `main_image` (`new_source_url`, `completion_token`, …), `video_urls`, `price`, `currency`, `availability`, `self_ai_disclosure` |
| `ads_catalog_update_product` | Update products (≤25 per call) | `catalog_id`, `items[{retailer_id}]` | `main_image`, `additional_images`, `videos` (URL, `completion_token`, `video_metadata_id`), `visibility` (published, hidden), `availability`, `condition` |
| `ads_catalog_delete_product` | Permanently delete products (≤25 per call) | `catalog_id`, `items[{retailer_id}]` | — |
| `ads_catalog_create_product_set` | Create a product set from a filter | `catalog_id`, `name`, `filter` | `retailer_id` |
| `ads_catalog_update_product_set` | Rename a set or change its filter | `product_set_id` | `name`, `filter`, `retailer_id`, `expected_state` |
| `ads_catalog_product_set_delete` | Delete a product set | `product_set_id` | — |
| `ads_catalog_create_product_feed` | Add a product feed | `catalog_id`, `name` | `schedule` (interval HOURLY, DAILY, WEEKLY, MONTHLY; `url`), `country`, `default_currency`, `feed_type` |
| `ads_catalog_update_product_feed` | Edit a feed or its schedule | `product_feed_id` | `name`, `replace_schedule`, `update_schedule`, `clear_replace_schedule`, `clear_update_schedule`, `delimiter`, `encoding`, `quoted_fields_mode`, `default_currency` |
| `ads_catalog_product_feed_delete` | Delete a feed and the products it brought in | `product_feed_id` | — |
| `ads_catalog_create_product_feed_upload_session` | Force a feed refresh now | `product_feed_id` | — |
| `ads_catalog_create_feed_rule` | Add a feed transformation rule | `product_feed_id`, `attribute`, `rule_type` (mapping_rule, value_mapping_rule, letter_case_rule, fallback_rule, regex_replace_rule) | `rule_parameters` |
| `ads_catalog_update_feed_rule` | Change a rule's parameters | `feed_rule_id`, `rule_parameters` | — |
| `ads_catalog_product_feed_delete_rule` | Delete a feed rule | `feed_rule_id` | — |
| `ads_catalog_event_source_connect` | Connect a pixel to a catalog | `catalog_id`, `event_source_id` | — |
| `ads_catalog_event_source_disconnect` | Disconnect a pixel from a catalog | `catalog_id`, `event_source_id` | — |
| `ads_catalog_create_video_template` | Build, preview and save product video templates | `product_set_id`, `mode` (add_library_asset, add_uploaded_asset, apply_meta_template, preview, save) | `assets_settings` (R9X16, R4X5), `text_overlays`, `timing`, `version_name`, `completion_token`, `replace_existing_template`, … |
| `ads_catalog_delete_video_template` | Delete or cancel a video template | `template_id`, `action` (delete, cancel) | — |

### Permissions (catalogs only)
| Tool | Purpose | Required |
|---|---|---|
| `ads_permission_preview_set_asset_permissions` | Preview a catalog access change; the user confirms on a card | `asset_id`, `recipient_id`, `permissions` (MANAGE, ADVERTISE, AA_ANALYZE) |
| `ads_permission_set_asset_permissions` | Applies the change; called by the card, not by you directly | `asset_id`, `recipient_id`, `permissions` |

---

## Summary

- **Total:** 119 tools: about 54 read-only (including 2 internal-only and `offer_report`) and about 65 write.
- **Image and video upload:** supported, three ways:
  - **Public URL:** `ads_creative_upload_media` with `upload_source=URL` and `media_type` IMAGE or VIDEO. You can also pass `image_url` directly in `ads_create_creative` (top level, cards, placement customizations, multi-media); it is downloaded into the account and stored by hash.
  - **Local file:**
    - Path 1: `ads_create_upload_url`, then a curl POST, then `ads_finalize_upload`. Accepts JPEG/PNG/GIF up to 30 MiB and MP4/MOV up to 500 MiB. Returns an image `hash` or a `video_id`.
    - Path 2: `ads_creative_upload_media` with `LOCAL_FILE`, which needs an interactive MCP Apps client.
  - **Existing media:** reference an `image_hash` or `video_id` already in the account (list them with `ads_get_ad_images` / `ads_get_ad_videos`).
  - **Catalog products:** media is added by URL or `completion_token` through the catalog product tools.
- **Video creatives:** supported:
  - Formats: single video, video cards in static carousels, mixed image/video in placement-customized and multi-media creatives, boosted video posts and reels, and catalog product video templates.
  - After upload a video must reach `status.video_status = "ready"` (poll `ads_get_ad_videos`) before it can be used.
  - Thumbnail: optional in `ads_create_creative`, but required inside an inline `video_data`.
- **Custom placements:** supported. Set `targeting.publisher_platforms` and the matching position fields on the ad set, or use the `placement` / `placement_soft_opt_out` fields. Leaving them out gives Advantage+ placements. You can also assign different assets to different placements with `placement_customizations` in `ads_create_creative`.
- **Deleting campaigns, ad sets and ads:** there is no dedicated delete tool. Delete with `ads_update_entity` and `fields={"status":"DELETED"}` (permanent), or set `ARCHIVED`.
  - The update tool's limits say archived objects can still be deleted, while other settings on archived or deleted objects can't be changed. Whether DELETED works directly on an active, non-archived object is not stated clearly.
  - Dedicated delete tools do exist for creatives, custom audiences, uploaded images, pixel events and parameters, catalog products, product sets, feeds, feed rules and video templates.
- **Pausing:**
  - **Live entity:** `ads_update_entity` with only `fields={"status":"PAUSED"}`. This changes the live object right away, even with draft mode on (`is_draft=false`). Do not call `ads_activate_entity` afterwards: it can undo the pause. Check the result with `ads_get_ad_entities`.
  - **Creation:** campaigns, ad sets and ads are created PAUSED, or staged as DRAFT because draft mode is on. They only go live through `ads_activate_entity`.
  - **Auto-pause:** outside draft mode, a substantial edit to an ACTIVE entity pauses it automatically.
  - **Other "pause" equivalents:**
    - Pixel event rules: `ads_pixel_event_update` with status INACTIVE
    - Feed refresh schedules: `ads_catalog_update_product_feed` with `clear_replace_schedule`
    - A/B tests: `ads_experiment_abtest_update_test` with `end_test_now` or `cancel`
