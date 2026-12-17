BEGIN;

-- Owner profile for Just Wings Ja
INSERT INTO public.users (id, email, name, role, is_active, onboarding_completed, is_mock_data)
VALUES ('c77c1d7e-89f4-4e31-b65d-f281d80c7789', 'justwingsja@hotbite.app', 'Just Wings Ja', 'restaurant', true, true, false);

-- Restaurant
INSERT INTO public.restaurants
  (id, owner_id, name, description, phone, email, address, latitude, longitude,
   cuisine_type, store_type, restaurant_payment_method, status, is_active, is_open,
   is_verified, is_mock_data, opening_time, closing_time, timezone, tags)
VALUES
  ('5e812a91-d27d-42c4-aa04-ba6541ce81db', 'c77c1d7e-89f4-4e31-b65d-f281d80c7789', 'Just Wings Ja', 'Kingston''s Best Wings! Jumbo wings tossed in signature Jamaican-inspired sauces, with seasoned fries, combos and party packs. Pick up or delivery.', '1-876-834-8207',
   'justwingsja@hotbite.app', 'Christar Villas Hotel, 99a Hope Road, Kingston 6', 18.0177, -76.7568,
   'Wings', 'food', 'CASH_PAYMENT', 'approved', true, true,
   true, false, '12:00:00', '21:00:00', 'America/Jamaica',
   ARRAY['Wings','Chicken','Fast Food','Jamaican']);

-- 6 Piece Wings & Seasoned Fries
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('8765ec80-965e-46e4-bbe6-3b63d5a9253c', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '6 Piece Wings & Seasoned Fries', '6 jumbo wings in the sauce of your choice, with a side of seasoned fries. Includes a free Biscoff cookie.', 1800, 'Meals', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('10a131b1-7867-4df0-b65c-8168dd36b53e', '8765ec80-965e-46e4-bbe6-3b63d5a9253c', 'Choose Your Sauce', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('e6a2f711-fe21-4e1e-98c8-fbeff12ca20c', '10a131b1-7867-4df0-b65c-8168dd36b53e', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('19de8b88-66af-459a-a910-f08f7d535eb2', '10a131b1-7867-4df0-b65c-8168dd36b53e', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('3171ec15-8957-4b93-8c46-745bcc4b04ed', '10a131b1-7867-4df0-b65c-8168dd36b53e', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('b07b6d8b-1153-43d5-937f-80335684e9c9', '10a131b1-7867-4df0-b65c-8168dd36b53e', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('775974cd-95cb-4f0d-aa8a-293cacd0124e', '10a131b1-7867-4df0-b65c-8168dd36b53e', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('086ea10b-30a2-434d-a380-2c0073603e33', '10a131b1-7867-4df0-b65c-8168dd36b53e', 'Weekly Special', 0, false, true, 5);

-- 12 Piece Wings & Seasoned Fries
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('d68db2db-2994-44a7-9c1f-3c3a5b46a7d0', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '12 Piece Wings & Seasoned Fries', '12 jumbo wings, choose 2 sauces, with seasoned fries. Includes a free Biscoff cookie.', 2500, 'Meals', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('8d898e70-fe94-4938-9d39-af67d4d5037c', 'd68db2db-2994-44a7-9c1f-3c3a5b46a7d0', 'Sauce #1', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('46fdb66a-1871-4f45-9456-9f99c21cd8fa', '8d898e70-fe94-4938-9d39-af67d4d5037c', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('074dd443-ec5e-4919-b270-0e6207c5497a', '8d898e70-fe94-4938-9d39-af67d4d5037c', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('adfa2904-905f-4447-a089-183a0ec5bdee', '8d898e70-fe94-4938-9d39-af67d4d5037c', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('2ea54d5e-dc21-410a-bf25-bd8c7ba42768', '8d898e70-fe94-4938-9d39-af67d4d5037c', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('2cb504db-bf79-43fe-be11-08477cd582d6', '8d898e70-fe94-4938-9d39-af67d4d5037c', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('2d7f8518-fc24-48b5-b9dc-1108b1afab31', '8d898e70-fe94-4938-9d39-af67d4d5037c', 'Weekly Special', 0, false, true, 5);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('73e800b7-f4bd-4e35-af08-9f7ec43b1892', 'd68db2db-2994-44a7-9c1f-3c3a5b46a7d0', 'Sauce #2', true, 1, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('7a11aac7-74ba-4327-94fb-3b13fb23399c', '73e800b7-f4bd-4e35-af08-9f7ec43b1892', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('764f6517-ec32-4512-b1e3-20b0afabc3b5', '73e800b7-f4bd-4e35-af08-9f7ec43b1892', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('a3bc6e11-a147-449b-a3c3-4c9f44853cfa', '73e800b7-f4bd-4e35-af08-9f7ec43b1892', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('9d046ad9-5f78-452f-be18-bcaa502334e0', '73e800b7-f4bd-4e35-af08-9f7ec43b1892', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('3efe9937-e92a-4fc6-a77d-a2a65f4b3117', '73e800b7-f4bd-4e35-af08-9f7ec43b1892', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('38ab889e-bb5d-4b94-8250-f4eb4401227c', '73e800b7-f4bd-4e35-af08-9f7ec43b1892', 'Weekly Special', 0, false, true, 5);

-- 18 Piece Wings & Seasoned Fries
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('d8fb3a85-07da-44c4-8a8a-dbc2ab3635d3', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '18 Piece Wings & Seasoned Fries', '18 jumbo wings, choose 2 sauces, with seasoned fries. Includes a free Biscoff cookie.', 3500, 'Meals', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('e627e870-b611-4916-85d2-3049e010e1aa', 'd8fb3a85-07da-44c4-8a8a-dbc2ab3635d3', 'Sauce #1', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('a91c794e-5be3-4966-87c3-6defcad313a2', 'e627e870-b611-4916-85d2-3049e010e1aa', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('1c36668b-77e0-4ae6-9098-42ae5e4de948', 'e627e870-b611-4916-85d2-3049e010e1aa', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('6f854934-09e1-471a-9703-514a03f4759e', 'e627e870-b611-4916-85d2-3049e010e1aa', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('f282945e-60a9-4cf7-ba34-1500b00b9adf', 'e627e870-b611-4916-85d2-3049e010e1aa', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('9fb2033c-2b43-4b63-8250-70b5b7207737', 'e627e870-b611-4916-85d2-3049e010e1aa', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('0466c75e-f75e-474d-91d0-0e90ce4f3122', 'e627e870-b611-4916-85d2-3049e010e1aa', 'Weekly Special', 0, false, true, 5);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('c62fcbe3-b2da-4fba-8327-9df33ce0b38e', 'd8fb3a85-07da-44c4-8a8a-dbc2ab3635d3', 'Sauce #2', true, 1, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('e0ed282c-3567-4cbd-9fdd-30fc29d73a34', 'c62fcbe3-b2da-4fba-8327-9df33ce0b38e', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('38eeea63-cbb2-4770-a987-53bc698ef43c', 'c62fcbe3-b2da-4fba-8327-9df33ce0b38e', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('c899d4c0-7ca0-4487-9f52-c2b825f1805d', 'c62fcbe3-b2da-4fba-8327-9df33ce0b38e', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('3e9f7e21-d3b2-4e15-b42a-3915a073847e', 'c62fcbe3-b2da-4fba-8327-9df33ce0b38e', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('e9449c66-3efb-44e2-b214-d722a570dd97', 'c62fcbe3-b2da-4fba-8327-9df33ce0b38e', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('4389c114-7958-4a32-bc26-f1f8fb5e7b49', 'c62fcbe3-b2da-4fba-8327-9df33ce0b38e', 'Weekly Special', 0, false, true, 5);

-- 6 Piece Wings Only
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('ccacebf6-02d8-40f5-a09b-3a7818f07a8b', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '6 Piece Wings Only', '6 jumbo wings tossed in the sauce of your choice. Includes a free Biscoff cookie.', 1600, 'Wings Only', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('59e30069-555f-48cc-8479-07cbecc83200', 'ccacebf6-02d8-40f5-a09b-3a7818f07a8b', 'Choose Your Sauce', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('f66a7268-61d9-440f-812b-e035f5078b57', '59e30069-555f-48cc-8479-07cbecc83200', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('a8e81f5d-13f5-44e7-bd78-7fae9a80ce61', '59e30069-555f-48cc-8479-07cbecc83200', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('db7a9366-c250-48bc-8411-53a447b7beab', '59e30069-555f-48cc-8479-07cbecc83200', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('7db64b71-64b3-4dba-ba88-fa73db82bf8e', '59e30069-555f-48cc-8479-07cbecc83200', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('b39cf373-3193-40ca-8eb4-73b69834ddb8', '59e30069-555f-48cc-8479-07cbecc83200', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('94bd6478-9844-4392-bf89-24ea8058bc8e', '59e30069-555f-48cc-8479-07cbecc83200', 'Weekly Special', 0, false, true, 5);

-- 12 Piece Wings Only
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('350bb7cb-29a4-4544-b4cd-7c34de5109bc', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '12 Piece Wings Only', '12 jumbo wings, choose 2 sauces. Includes a free Biscoff cookie.', 2200, 'Wings Only', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('4c4182d6-929f-4a25-bc23-480f049bc7ce', '350bb7cb-29a4-4544-b4cd-7c34de5109bc', 'Sauce #1', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('a0b3bb0f-a171-4b1d-94be-f320b3684990', '4c4182d6-929f-4a25-bc23-480f049bc7ce', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('b351983f-913b-48cc-b797-3e52e369a715', '4c4182d6-929f-4a25-bc23-480f049bc7ce', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('f9dfd2e7-5e65-47cc-b4e2-cc0803d8b00a', '4c4182d6-929f-4a25-bc23-480f049bc7ce', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('1248eadf-885d-42bd-966c-c2e688db9a67', '4c4182d6-929f-4a25-bc23-480f049bc7ce', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('25aea86e-03aa-420b-9807-edbbf2b5d00c', '4c4182d6-929f-4a25-bc23-480f049bc7ce', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('3123e6d8-d8ec-4ba5-96f6-2a762a5c5c0b', '4c4182d6-929f-4a25-bc23-480f049bc7ce', 'Weekly Special', 0, false, true, 5);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('a6cb60c6-f1d5-425d-ae13-fbdefee977c9', '350bb7cb-29a4-4544-b4cd-7c34de5109bc', 'Sauce #2', true, 1, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('1fc3cb6e-72ae-4d4b-ab28-a3f8b4f9902e', 'a6cb60c6-f1d5-425d-ae13-fbdefee977c9', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('d12ac710-f264-4ed0-934c-1e8aab7f8ca4', 'a6cb60c6-f1d5-425d-ae13-fbdefee977c9', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('ce243683-58c4-411c-a598-316113849636', 'a6cb60c6-f1d5-425d-ae13-fbdefee977c9', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('eb1e31ec-0267-4f13-9a82-19d283390141', 'a6cb60c6-f1d5-425d-ae13-fbdefee977c9', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('75bb150b-e263-41de-83e3-aec431c2b6b5', 'a6cb60c6-f1d5-425d-ae13-fbdefee977c9', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('9fdbd3b9-64f4-4a02-b45d-473669071d26', 'a6cb60c6-f1d5-425d-ae13-fbdefee977c9', 'Weekly Special', 0, false, true, 5);

-- 18 Piece Wings Only
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('dfea964b-84b6-445a-8c4d-391c7a9bb69f', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '18 Piece Wings Only', '18 jumbo wings, choose 2 sauces. Includes a free Biscoff cookie.', 3200, 'Wings Only', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('d8c9cd42-50e1-4ce1-a96a-a5a7be169a9e', 'dfea964b-84b6-445a-8c4d-391c7a9bb69f', 'Sauce #1', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('7355c603-674f-4285-b406-de11076eac9f', 'd8c9cd42-50e1-4ce1-a96a-a5a7be169a9e', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('47dd2827-add1-4ad9-8963-2ca45bcc908b', 'd8c9cd42-50e1-4ce1-a96a-a5a7be169a9e', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('801dcc29-590c-48c4-9b07-4cdf2dec205c', 'd8c9cd42-50e1-4ce1-a96a-a5a7be169a9e', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('a3a105fb-edd3-40a8-a478-1220f8af365a', 'd8c9cd42-50e1-4ce1-a96a-a5a7be169a9e', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('9cfc88f6-7cd1-46a4-a811-e5028c9078d7', 'd8c9cd42-50e1-4ce1-a96a-a5a7be169a9e', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('d135d43f-6589-42c1-ac3b-ffd48c68663c', 'd8c9cd42-50e1-4ce1-a96a-a5a7be169a9e', 'Weekly Special', 0, false, true, 5);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('e0b29150-6e1d-4f79-baac-1d492b930ced', 'dfea964b-84b6-445a-8c4d-391c7a9bb69f', 'Sauce #2', true, 1, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('030b95e2-d74e-4311-a602-31387d269e93', 'e0b29150-6e1d-4f79-baac-1d492b930ced', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('1a82fe00-8cba-4e4a-9a53-bfab87725795', 'e0b29150-6e1d-4f79-baac-1d492b930ced', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('3c90d797-9caf-4782-8535-05b48825074f', 'e0b29150-6e1d-4f79-baac-1d492b930ced', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('0794ca31-ba9f-4587-a8e8-9bd9a9261d33', 'e0b29150-6e1d-4f79-baac-1d492b930ced', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('e2e48561-ada8-41ca-a562-3258be0ad394', 'e0b29150-6e1d-4f79-baac-1d492b930ced', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('2b39b918-ba5b-4393-8a57-7e7c231465e8', 'e0b29150-6e1d-4f79-baac-1d492b930ced', 'Weekly Special', 0, false, true, 5);

-- 6 Piece Wings Combo
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('cd17226a-50a0-4d3c-9d1e-c499f7c73003', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '6 Piece Wings Combo', '6 jumbo wings in the sauce of your choice, seasoned fries and a 330ml I-Cool beverage. Includes a free Biscoff cookie.', 1950, 'Combos', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('b0890814-e7b7-403a-8e56-10a0dcdec6d8', 'cd17226a-50a0-4d3c-9d1e-c499f7c73003', 'Choose Your Sauce', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('cebc680a-d7f7-47d1-9b3d-c95ec875c0ab', 'b0890814-e7b7-403a-8e56-10a0dcdec6d8', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('87137d1a-4634-48a8-a020-171c0188d2d0', 'b0890814-e7b7-403a-8e56-10a0dcdec6d8', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('6a63d12b-34c5-43c2-8fe6-ea4e51ff3dee', 'b0890814-e7b7-403a-8e56-10a0dcdec6d8', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('abc9b8e4-a90b-42c0-b5a6-57df0fbade2b', 'b0890814-e7b7-403a-8e56-10a0dcdec6d8', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('9adf1248-9e1d-40fa-b479-63d37b8c0322', 'b0890814-e7b7-403a-8e56-10a0dcdec6d8', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('13ab1751-5dc4-4fef-bcc2-c5d6e8a2f66e', 'b0890814-e7b7-403a-8e56-10a0dcdec6d8', 'Weekly Special', 0, false, true, 5);

-- 12 Piece Wings Combo
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('4b548aab-358a-43e3-8044-85938194b2c6', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '12 Piece Wings Combo', '12 jumbo wings, choose 2 sauces, seasoned fries and a 330ml I-Cool beverage. Includes a free Biscoff cookie.', 2650, 'Combos', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('64f055d5-2633-44cd-b606-999ace4d518a', '4b548aab-358a-43e3-8044-85938194b2c6', 'Sauce #1', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('23bb0cb8-ce02-4a83-9b0f-b6a9859966d9', '64f055d5-2633-44cd-b606-999ace4d518a', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('7728aa54-148b-4970-bfa5-15d19aaffd41', '64f055d5-2633-44cd-b606-999ace4d518a', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('8daa5c6f-d723-4f5d-9d32-d335f1b76c7f', '64f055d5-2633-44cd-b606-999ace4d518a', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('23582270-92cb-4639-8767-c4ade274c46a', '64f055d5-2633-44cd-b606-999ace4d518a', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('9cac888d-1042-4f8f-a7ea-e878d376ab53', '64f055d5-2633-44cd-b606-999ace4d518a', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('58187707-dff0-4ee1-8bc0-3bf06807b50b', '64f055d5-2633-44cd-b606-999ace4d518a', 'Weekly Special', 0, false, true, 5);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('cac312e4-4f79-43d4-8235-aede7de3156f', '4b548aab-358a-43e3-8044-85938194b2c6', 'Sauce #2', true, 1, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('ec11a860-d7ec-456e-965f-ca5cfe131a61', 'cac312e4-4f79-43d4-8235-aede7de3156f', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('c5345fef-398b-4312-b383-758d2068a02a', 'cac312e4-4f79-43d4-8235-aede7de3156f', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('8c4a249f-95d9-4d18-abdc-217bbe3ec0cc', 'cac312e4-4f79-43d4-8235-aede7de3156f', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('bc4f26e5-7611-453f-8c98-b11dd88185e8', 'cac312e4-4f79-43d4-8235-aede7de3156f', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('df371ec3-6f64-408b-9527-bd994c07292d', 'cac312e4-4f79-43d4-8235-aede7de3156f', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('36b53942-d96b-4330-bb75-05ae1b822271', 'cac312e4-4f79-43d4-8235-aede7de3156f', 'Weekly Special', 0, false, true, 5);

-- 18 Piece Wings Combo
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('060bba47-ef97-4085-af14-bb5a60b37012', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '18 Piece Wings Combo', '18 jumbo wings, choose 2 sauces, seasoned fries and a 330ml I-Cool beverage. Includes a free Biscoff cookie.', 3650, 'Combos', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('bd5b04c5-9ff7-4268-ad4a-ef7921e26071', '060bba47-ef97-4085-af14-bb5a60b37012', 'Sauce #1', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('798b60ca-c47c-483e-bbc2-dd958703c39b', 'bd5b04c5-9ff7-4268-ad4a-ef7921e26071', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('3620600f-ef85-45ae-baac-6c3c16c59e87', 'bd5b04c5-9ff7-4268-ad4a-ef7921e26071', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('eb691a60-5eda-43a7-a423-ce09d0ad4e28', 'bd5b04c5-9ff7-4268-ad4a-ef7921e26071', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('f97b572f-ece2-41b9-ac6b-36878cd15e00', 'bd5b04c5-9ff7-4268-ad4a-ef7921e26071', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('6ee0ad4c-5de5-4740-94db-2aa51c941d13', 'bd5b04c5-9ff7-4268-ad4a-ef7921e26071', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('b488ef56-f9bb-4068-b5b4-d3adfac170ff', 'bd5b04c5-9ff7-4268-ad4a-ef7921e26071', 'Weekly Special', 0, false, true, 5);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('78d576ea-3358-4913-9a8f-64d3df1c2d65', '060bba47-ef97-4085-af14-bb5a60b37012', 'Sauce #2', true, 1, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('0a128158-bffb-406a-b4f5-e50b5a530eb7', '78d576ea-3358-4913-9a8f-64d3df1c2d65', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('73fd7885-ecbb-4af7-aed5-ea5a865a00b2', '78d576ea-3358-4913-9a8f-64d3df1c2d65', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('035cbdef-34e9-463b-b4de-7b511c4bb907', '78d576ea-3358-4913-9a8f-64d3df1c2d65', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('71d76d10-4fb2-4f1d-bb48-bfb00966f291', '78d576ea-3358-4913-9a8f-64d3df1c2d65', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('8a155e75-33b2-4b1e-9e13-514a1c84dfc0', '78d576ea-3358-4913-9a8f-64d3df1c2d65', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('50c2237e-e12f-41e8-bc6b-9099f9d827b9', '78d576ea-3358-4913-9a8f-64d3df1c2d65', 'Weekly Special', 0, false, true, 5);

-- 36 Piece Wings Party Package
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('dfcae3f3-9be3-4154-8740-031c1d21d306', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '36 Piece Wings Party Package', '36 jumbo wings for the crew, choose 2 sauces.', 7000, 'Party Packages', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('0a21c9f1-7b99-4c4f-bf52-9be1fb666df4', 'dfcae3f3-9be3-4154-8740-031c1d21d306', 'Sauce #1', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('0aae69ff-0f8f-41e8-96ea-d7e729602c62', '0a21c9f1-7b99-4c4f-bf52-9be1fb666df4', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('6048137a-16d9-446d-b65f-ffb947678d90', '0a21c9f1-7b99-4c4f-bf52-9be1fb666df4', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('79c686fb-8cf8-45e1-ba03-b3d470ce107e', '0a21c9f1-7b99-4c4f-bf52-9be1fb666df4', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('3e54005e-7f79-4890-bbd3-99cca0f13f26', '0a21c9f1-7b99-4c4f-bf52-9be1fb666df4', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('ceb01e71-9aed-40fd-8631-86d70df19e64', '0a21c9f1-7b99-4c4f-bf52-9be1fb666df4', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('d3568c57-2365-4d59-a998-1c1634148d00', '0a21c9f1-7b99-4c4f-bf52-9be1fb666df4', 'Weekly Special', 0, false, true, 5);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('f912ea04-875a-4f1c-a602-e34162c70ed4', 'dfcae3f3-9be3-4154-8740-031c1d21d306', 'Sauce #2', true, 1, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('6f9571d5-0713-4905-8fc4-03034edaa2f0', 'f912ea04-875a-4f1c-a602-e34162c70ed4', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('4b782f5a-4d56-40bf-beb8-7d939ac170de', 'f912ea04-875a-4f1c-a602-e34162c70ed4', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('55c68bcb-b456-4819-b9dd-d2ac6ebeb1e8', 'f912ea04-875a-4f1c-a602-e34162c70ed4', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('cb0e5999-8998-4f5d-ba9d-1ac7becd78f0', 'f912ea04-875a-4f1c-a602-e34162c70ed4', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('999f2604-af9b-482a-b421-473cf5208d8f', 'f912ea04-875a-4f1c-a602-e34162c70ed4', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('0215c933-d3d5-472c-be44-838f2ecb9d3e', 'f912ea04-875a-4f1c-a602-e34162c70ed4', 'Weekly Special', 0, false, true, 5);

-- 72 Piece Wings Party Package
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('57df5239-f38a-4570-9db0-0a9ec7fd8248', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '72 Piece Wings Party Package', '72 jumbo wings for the party, choose 2 sauces.', 14000, 'Party Packages', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('9730fb24-b98f-401b-a190-d957f77f92d4', '57df5239-f38a-4570-9db0-0a9ec7fd8248', 'Sauce #1', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('e36eb19d-4924-442a-8bd9-052a2dfeba50', '9730fb24-b98f-401b-a190-d957f77f92d4', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('83323581-6228-4a3f-887e-d7cf26fd0fc7', '9730fb24-b98f-401b-a190-d957f77f92d4', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('dc966eb4-4751-497f-a23a-9e8aeff92bab', '9730fb24-b98f-401b-a190-d957f77f92d4', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('a48a984f-b675-48a6-9b1d-01633402593a', '9730fb24-b98f-401b-a190-d957f77f92d4', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('2859ee49-6cc5-4760-895a-c5a8911b62b8', '9730fb24-b98f-401b-a190-d957f77f92d4', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('805030a2-5dcd-4472-a331-5babb402d9ca', '9730fb24-b98f-401b-a190-d957f77f92d4', 'Weekly Special', 0, false, true, 5);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('6d9cbed2-6ad8-4618-b81e-8a6456dd5b50', '57df5239-f38a-4570-9db0-0a9ec7fd8248', 'Sauce #2', true, 1, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('1caf7e85-2826-4950-a05b-9876895c81ca', '6d9cbed2-6ad8-4618-b81e-8a6456dd5b50', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('71d92fce-e394-4a0a-9b8b-c8135713a2a4', '6d9cbed2-6ad8-4618-b81e-8a6456dd5b50', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('aa7435a6-b4c2-46c3-9911-8656f4c5614b', '6d9cbed2-6ad8-4618-b81e-8a6456dd5b50', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('2c5aabee-05e6-461c-ad98-205f731ef54c', '6d9cbed2-6ad8-4618-b81e-8a6456dd5b50', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('12932d94-94b3-48b1-8fc7-71b9870d7543', '6d9cbed2-6ad8-4618-b81e-8a6456dd5b50', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('054ffa02-334a-4b49-87cd-d95d3a6aef3f', '6d9cbed2-6ad8-4618-b81e-8a6456dd5b50', 'Weekly Special', 0, false, true, 5);

-- 108 Piece Wings Party Package
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('99662b8c-f8b1-440e-9525-708f1e20d153', '5e812a91-d27d-42c4-aa04-ba6541ce81db', '108 Piece Wings Party Package', '108 jumbo wings for a crowd, choose 2 sauces.', 21000, 'Party Packages', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('f7901e82-ed7b-4ca3-ab0e-2d3f5a153b29', '99662b8c-f8b1-440e-9525-708f1e20d153', 'Sauce #1', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('43c7f070-9aef-4073-bdd7-cd84506fc0a6', 'f7901e82-ed7b-4ca3-ab0e-2d3f5a153b29', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('843e370d-19b0-4c47-badb-671b9d9372bb', 'f7901e82-ed7b-4ca3-ab0e-2d3f5a153b29', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('f4e1b18e-79ef-4b82-b534-3636b2570762', 'f7901e82-ed7b-4ca3-ab0e-2d3f5a153b29', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('d9a5c1c5-1f2f-40a9-83d1-f7efa2319f4b', 'f7901e82-ed7b-4ca3-ab0e-2d3f5a153b29', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('3158fc10-0723-4a99-a08d-187a6420f46c', 'f7901e82-ed7b-4ca3-ab0e-2d3f5a153b29', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('f1bb09e5-7825-4c13-9323-b92fd3a26797', 'f7901e82-ed7b-4ca3-ab0e-2d3f5a153b29', 'Weekly Special', 0, false, true, 5);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('7c29c381-a4f9-42bc-936d-129794d279c2', '99662b8c-f8b1-440e-9525-708f1e20d153', 'Sauce #2', true, 1, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('e675fc85-7383-4c87-9e5c-550046b7c7ad', '7c29c381-a4f9-42bc-936d-129794d279c2', 'Bush Fire (Jerk) ⭐ Best Seller', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('ee9d5111-993d-4dfb-9750-08c2a9fbd804', '7c29c381-a4f9-42bc-936d-129794d279c2', 'Caribbean Sweet & Spicy', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('b2f24698-f4d3-4e98-be00-d52edcee338e', '7c29c381-a4f9-42bc-936d-129794d279c2', 'Island Ting (Spicy)', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('c497635d-37cd-4bbe-80eb-fc5d19afd68a', '7c29c381-a4f9-42bc-936d-129794d279c2', 'Countryside BBQ', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('d51fb033-727f-4768-b3be-e06ddbd4a3b4', '7c29c381-a4f9-42bc-936d-129794d279c2', 'Dragon''s Bay ⭐ Best Seller', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('e7cb38a8-7638-493f-a73a-767e933b7c60', '7c29c381-a4f9-42bc-936d-129794d279c2', 'Weekly Special', 0, false, true, 5);

-- Seasoned Fries
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('83e15aac-33cb-45f8-a25c-d6cdd211ca0d', '5e812a91-d27d-42c4-aa04-ba6541ce81db', 'Seasoned Fries', 'A side of golden seasoned fries.', 500, 'Sides', true, 'food', false);

-- Fresh Baked Vanilla Cup Cakes
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('3e6d5a64-7f27-409a-8860-6f5b0f4177f8', '5e812a91-d27d-42c4-aa04-ba6541ce81db', 'Fresh Baked Vanilla Cup Cakes', 'Freshly baked vanilla cup cakes.', 350, 'Desserts', true, 'food', false);

-- Happy Birthday Cup Cake Topper
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('7a6db1c0-2a03-4b27-923b-17cfd74a49fe', '5e812a91-d27d-42c4-aa04-ba6541ce81db', 'Happy Birthday Cup Cake Topper', 'A ''Happy Birthday'' topper for your cup cakes.', 200, 'Desserts', true, 'food', false);

-- Beverages
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('6c8124b4-ebe8-4d45-9acd-5697db194d44', '5e812a91-d27d-42c4-aa04-ba6541ce81db', 'Beverages', 'Choose a cold beverage.', 200, 'Beverages', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('8604b415-6ca6-4d22-8f63-e7f1321349d5', '6c8124b4-ebe8-4d45-9acd-5697db194d44', 'Choose Your Beverage', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('7ad04b3c-0b79-427e-942f-df7b4263689d', '8604b415-6ca6-4d22-8f63-e7f1321349d5', 'D&G Soda (Assorted)', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('2d874f98-443d-4eff-af50-ceb7eaeb69cc', '8604b415-6ca6-4d22-8f63-e7f1321349d5', 'Pepsi', 50, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('f29a24e4-687f-4b2a-87d7-c8153c8ead68', '8604b415-6ca6-4d22-8f63-e7f1321349d5', 'Water', 50, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('88de4963-52e6-44dc-b7f5-9e967f8bce38', '8604b415-6ca6-4d22-8f63-e7f1321349d5', 'I-Cool (Assorted) 500ml', 50, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('4d330492-8d5a-422e-9eb2-53a8e44e24d4', '8604b415-6ca6-4d22-8f63-e7f1321349d5', 'Tropical Rhythm', 150, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('fdbce8e6-da95-46f0-9981-5a43963ef042', '8604b415-6ca6-4d22-8f63-e7f1321349d5', 'Cranberry Juice (Assorted)', 150, false, true, 5);

-- Flavored Red Bull
INSERT INTO public.menus (id, restaurant_id, name, description, price, category, is_available, product_type, is_mock_data)
VALUES ('721e7ab0-3d74-4573-ae46-acad0145764c', '5e812a91-d27d-42c4-aa04-ba6541ce81db', 'Flavored Red Bull', 'Flavored Red Bull energy drink.', 850, 'Beverages', true, 'food', false);
INSERT INTO public.menu_option_groups (id, menu_item_id, name, is_required, max_selections, sort_order)
VALUES ('fc7f0664-93bd-4e3f-b7ee-3175dc9efd90', '721e7ab0-3d74-4573-ae46-acad0145764c', 'Choose Your Flavor', true, 1, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('fd98a690-9470-4481-b2f7-6ecdd2ec8b6a', 'fc7f0664-93bd-4e3f-b7ee-3175dc9efd90', 'Fuji Apple & Ginger', 0, true, true, 0);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('c0ebad2c-a710-43cc-ae9d-d219b161ca6a', 'fc7f0664-93bd-4e3f-b7ee-3175dc9efd90', 'Coconut Berry', 0, false, true, 1);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('4ea9848a-7136-469f-9151-7b92c3e1fce0', 'fc7f0664-93bd-4e3f-b7ee-3175dc9efd90', 'Vanilla Ice', 0, false, true, 2);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('0d631a21-6e24-4173-8686-6eb7bd8555f2', 'fc7f0664-93bd-4e3f-b7ee-3175dc9efd90', 'Wild Berry', 0, false, true, 3);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('77171301-097d-49f7-bb29-5b4a2643576f', 'fc7f0664-93bd-4e3f-b7ee-3175dc9efd90', 'Watermelon', 0, false, true, 4);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('9d6537ff-5cb1-4444-866d-43d853e78ccd', 'fc7f0664-93bd-4e3f-b7ee-3175dc9efd90', 'White Peach', 0, false, true, 5);
INSERT INTO public.menu_option_choices (id, group_id, name, price, is_default, is_available, sort_order)
VALUES ('491b6224-09b0-4b14-b550-6c79d45ae046', 'fc7f0664-93bd-4e3f-b7ee-3175dc9efd90', 'Pistachio Berry', 0, false, false, 6);

NOTIFY pgrst, 'reload schema';
COMMIT;