insert into rules.model_versions (model_id, model_code, version_code, language_version) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'OUTPATIENT', '2', 'CORE-2'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'DEATH', '1', 'CORE-2'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'SHARE', '1', 'CORE-2'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'NET', '1', 'CORE-2'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'QUAKE', '1', 'CORE-2');

insert into rules.nodes (model_id, node_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'expenses'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'payments'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'history'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'policy_year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'days'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'zero'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'max_count'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'd1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'd2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cap'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'always'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'duplicate'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'exhausted'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'ok'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'deductible'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'paid_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'case_key'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'annual'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'prior'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'original'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'paid_amount'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'qualified'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'other'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'service_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'self_paid'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'on_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day_costs'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cost'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'already'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'full'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'known_plan'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'reason'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'offset'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'net'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'limit'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'bounded'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'positive'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'allowed'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'amount'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'receipts'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'insured'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'amount'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'owner'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'value'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'match'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'selected'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'total'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'pay'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'contracts'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'own'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'limit'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'rank'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'at'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'face'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'earlier'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'equal'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'prev'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'tier'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'used'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pool'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'zero'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'remain'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'available'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'weight'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'portion'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pay'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'loss'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'ratio'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'deduct'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'zero'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'scaled'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'net'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'pay'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'events'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'ratio'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'deduct'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'when'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'loss'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'span'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'group_loss'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'pay'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'by_time'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'separate');

insert into rules.input_nodes (model_id, node_code, source_code, data_type) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'expenses', 'EXPENSES', 'ROWS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'payments', 'OTHER_PAYMENTS', 'ROWS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'history', 'HISTORY', 'ROWS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'policy_year', 'POLICY_YEAR', 'CODE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'day', 'PROCEDURE_DAY', 'DATE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'days', 'PAID_PROCEDURES', 'BENEFIT_ROWS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan', 'PLAN_CODE', 'CODE'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'receipts', 'RECEIPTS', 'ROWS'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'insured', 'INSURED', 'CODE'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'amount', 'AMOUNT', 'MONEY'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'contracts', 'CONTRACTS', 'ROWS'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'own', 'OWN', 'MONEY'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'limit', 'LIMIT', 'MONEY'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'rank', 'RANK', 'INSTANT'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'loss', 'LOSS', 'MONEY'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'ratio', 'RATIO', 'NUMBER'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'deduct', 'DEDUCT', 'MONEY'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'events', 'EVENTS', 'ROWS'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'ratio', 'RATIO', 'NUMBER'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'deduct', 'DEDUCT', 'MONEY');

insert into rules.benefit_inputs (model_id, node_code, benefit_scheme, benefit_version, benefit_code, provision_ref) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'days', 'CORE', '1', 'INPATIENT', '8.3.8'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'days', 'CORE', '1', 'INPATIENT', '8.3.9');

insert into rules.constants (model_id, node_code, data_type, literal) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'zero', 'MONEY', '0'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'max_count', 'NUMBER', '6'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan1', 'CODE', 'P1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'plan2', 'CODE', 'P2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'd1', 'MONEY', '15000'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'd2', 'MONEY', '20000'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cap', 'MONEY', '25000'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'always', 'BOOLEAN', 'true'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'duplicate', 'CODE', 'COVERED_ELSEWHERE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'exhausted', 'CODE', 'COUNT_LIMIT'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'ok', 'CODE', 'PROCEED'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'zero', 'MONEY', '0'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'zero', 'MONEY', '0'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'span', 'NUMBER', '72');

insert into rules.operations (model_id, node_code, operator_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p1', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p2', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_year', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'annual', 'FILTER'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'prior', 'COUNT_DISTINCT'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'qualified', 'FILTER'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'other', 'SUM'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'on_day', 'EQ'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day_costs', 'FILTER'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cost', 'SUM'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'already', 'EXISTS'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'full', 'GE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'known_plan', 'GE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'offset', 'MAX'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'net', 'SUB'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'limit', 'SUB'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'bounded', 'MIN'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'positive', 'MAX'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'allowed', 'EQ'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'match', 'EQ'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'selected', 'FILTER'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'total', 'SUM'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'pay', 'SUB'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'earlier', 'LT'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'equal', 'EQ'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'prev', 'FILTER'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'tier', 'FILTER'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'used', 'SUM'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pool', 'SUM'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'remain', 'SUB'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'available', 'MAX'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'weight', 'DIV'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'portion', 'MUL'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pay', 'MIN'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'scaled', 'MUL'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'net', 'SUB'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'pay', 'MAX'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups', 'WINDOW_HOURS'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'group_loss', 'SUM'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'pay', 'GROUP_TOTAL'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'by_time', 'GROUP_BY'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'separate', 'GROUP_TOTAL');

insert into rules.arguments (model_id, node_code, position_no, operand_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p1', 1, 'plan'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p1', 2, 'plan1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p2', 1, 'plan'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'p2', 2, 'plan2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day', 1, 'paid_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day', 2, 'day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_year', 1, 'year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_year', 2, 'policy_year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'annual', 1, 'history'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'annual', 2, 'same_year'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'prior', 1, 'annual'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'prior', 2, 'case_key'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'qualified', 1, 'payments'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'qualified', 2, 'original'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'other', 1, 'qualified'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'other', 2, 'paid_amount'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'on_day', 1, 'service_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'on_day', 2, 'day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day_costs', 1, 'expenses'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'same_day_costs', 2, 'on_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cost', 1, 'same_day_costs'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'cost', 2, 'self_paid'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'already', 1, 'days'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'already', 2, 'same_day'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'full', 1, 'prior'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'full', 2, 'max_count'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'known_plan', 1, 'deductible'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'known_plan', 2, 'zero'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'offset', 1, 'deductible'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'offset', 2, 'other'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'net', 1, 'cost'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'net', 2, 'offset'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'limit', 1, 'cap'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'limit', 2, 'deductible'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'bounded', 1, 'net'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'bounded', 2, 'limit'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'positive', 1, 'zero'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'positive', 2, 'bounded'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'allowed', 1, 'reason'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'allowed', 2, 'ok'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'match', 1, 'owner'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'match', 2, 'insured'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'selected', 1, 'receipts'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'selected', 2, 'match'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'total', 1, 'selected'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'total', 2, 'value'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'pay', 1, 'amount'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'pay', 2, 'total'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'earlier', 1, 'at'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'earlier', 2, 'rank'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'equal', 1, 'at'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'equal', 2, 'rank'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'prev', 1, 'contracts'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'prev', 2, 'earlier'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'tier', 1, 'contracts'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'tier', 2, 'equal'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'used', 1, 'prev'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'used', 2, 'face'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pool', 1, 'tier'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pool', 2, 'face'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'remain', 1, 'limit'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'remain', 2, 'used'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'available', 1, 'zero'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'available', 2, 'remain'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'weight', 1, 'own'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'weight', 2, 'pool'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'portion', 1, 'available'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'portion', 2, 'weight'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pay', 1, 'own'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'pay', 2, 'portion'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'scaled', 1, 'loss'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'scaled', 2, 'ratio'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'net', 1, 'scaled'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'net', 2, 'deduct'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'pay', 1, 'zero'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'pay', 2, 'net'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups', 1, 'events'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups', 2, 'when'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'groups', 3, 'span'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'group_loss', 1, 'events'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'group_loss', 2, 'loss'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'pay', 1, 'groups'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'pay', 2, 'per_event'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'by_time', 1, 'events'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'by_time', 2, 'when'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'separate', 1, 'by_time'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'separate', 2, 'per_event');

insert into rules.decision_tables (model_id, node_code, hit_policy) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'deductible', 'UNIQUE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen', 'FIRST'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'reason', 'UNIQUE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'amount', 'FIRST');

insert into rules.decision_rows (model_id, node_code, row_no, condition_code, result_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'deductible', 10, 'p1', 'd1'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'deductible', 20, 'p2', 'd2'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen', 10, 'already', 'duplicate'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen', 20, 'full', 'exhausted'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'screen', 30, 'always', 'ok'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'reason', 10, 'known_plan', 'screen'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'amount', 10, 'allowed', 'positive'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'amount', 20, 'always', 'zero');

insert into rules.outputs (model_id, output_code, node_code) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'PAYABLE', 'amount'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'ROUTING_REASON', 'reason'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'PAYABLE', 'pay'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'PAYABLE', 'pay'),
  ('6bb82f1a-d1a3-553b-b90e-99a25921e360', 'PAYABLE', 'pay'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'PAYABLE', 'pay');

insert into rules.row_fields (model_id, node_code, input_code, field_code, data_type) values
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'paid_day', 'days', 'day', 'DATE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'year', 'history', 'year', 'CODE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'case_key', 'history', 'case_key', 'CODE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'original', 'payments', 'original', 'BOOLEAN'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'paid_amount', 'payments', 'amount', 'MONEY'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'service_day', 'expenses', 'day', 'DATE'),
  ('aab556d9-17d9-471f-830a-30ae6851ff52', 'self_paid', 'expenses', 'self_paid', 'MONEY'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'owner', 'receipts', 'recipient', 'CODE'),
  ('1c443009-dec9-5f01-a665-1af7022fd103', 'value', 'receipts', 'amount', 'MONEY'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'at', 'contracts', 'at', 'INSTANT'),
  ('cd7a37e2-855c-5525-b82f-07ba04347dd1', 'face', 'contracts', 'face', 'MONEY'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'when', 'events', 'when', 'INSTANT'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'loss', 'events', 'loss', 'MONEY');

insert into rules.model_calls (model_id, node_code, callee_id, output_code) values
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event', '6bb82f1a-d1a3-553b-b90e-99a25921e360', 'PAYABLE');

insert into rules.call_arguments (model_id, node_code, parameter_code, argument_code) values
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event', 'loss', 'group_loss'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event', 'ratio', 'ratio'),
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'per_event', 'deduct', 'deduct');

insert into rules.output_overrides (model_id, output_code, modifier_id, priority_no, replacement_code) values
  ('6cf65eb7-7d93-5ff0-bf7b-70634c51cf29', 'PAYABLE', '7d58bab7-172e-510e-b465-87173d484e63', 10, 'separate');
insert into rules.model_versions values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'RATE', '1', 'CORE-2');
insert into rules.nodes values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'surgery'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'a'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'b'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'r1'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'r2'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'label'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ca'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'cb'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'rate');
insert into rules.input_nodes values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'surgery', 'SURGERY', 'CODE');
insert into rules.constants values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'a', 'CODE', 'APPENDIX'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'b', 'CODE', 'GALLBLADDER'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'r1', 'NUMBER', '0.58'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'r2', 'NUMBER', '0.82'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'label', 'CODE', 'RATE');
insert into rules.operations values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ca', 'EQ'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'cb', 'EQ');
insert into rules.arguments values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ca', 1, 'surgery'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ca', 2, 'a'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'cb', 1, 'surgery'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'cb', 2, 'b');
insert into rules.decision_tables values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'rate', 'UNIQUE');
insert into rules.decision_rows values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'rate', 10, 'ca', 'r1'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'rate', 20, 'cb', 'r2');
insert into rules.outputs values
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'PAYABLE', 'rate'),
('2143831c-25a5-5fdf-881a-943eb4955e5b', 'ROUTING_REASON', 'label');

insert into rules.model_versions values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'SURGERY', '1', 'CORE-2');
insert into rules.nodes values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'surgery'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cost'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'a'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'b'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'r1'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'r2'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cap'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'factor'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'top'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'label'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ca'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cb'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'limit'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'base'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'amount'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'pay'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'rate');
insert into rules.input_nodes values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'surgery', 'SURGERY', 'CODE'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cost', 'COST', 'MONEY');
insert into rules.constants values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'a', 'CODE', 'APPENDIX'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'b', 'CODE', 'GALLBLADDER'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'r1', 'NUMBER', '0.58'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'r2', 'NUMBER', '0.82'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cap', 'MONEY', '5000'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'factor', 'NUMBER', '0.30'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'top', 'MONEY', '1500'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'label', 'CODE', 'SURGERY');
insert into rules.operations values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ca', 'EQ'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cb', 'EQ'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'limit', 'MUL'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'base', 'MIN'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'amount', 'MUL'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'pay', 'MIN');
insert into rules.arguments values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ca', 1, 'surgery'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ca', 2, 'a'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cb', 1, 'surgery'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'cb', 2, 'b'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'limit', 1, 'cap'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'limit', 2, 'rate'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'base', 1, 'cost'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'base', 2, 'limit'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'amount', 1, 'base'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'amount', 2, 'factor'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'pay', 1, 'top'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'pay', 2, 'amount');
insert into rules.decision_tables values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'rate', 'UNIQUE');
insert into rules.decision_rows values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'rate', 10, 'ca', 'r1'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'rate', 20, 'cb', 'r2');
insert into rules.outputs values
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'PAYABLE', 'pay'),
('56a2a71f-c46d-5b99-b48b-961be846c1cd', 'ROUTING_REASON', 'label');

insert into rules.model_versions values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'READMIT', '1', 'CORE-2');
insert into rules.nodes values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'start'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'end'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'hospital_a'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'hospital_b'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'bound'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'no'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'yes'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'label'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'gap'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'within'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'same'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'merge');
insert into rules.input_nodes values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'start', 'START', 'DATE'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'end', 'END', 'DATE'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'hospital_a', 'HOSPITAL_A', 'CODE'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'hospital_b', 'HOSPITAL_B', 'CODE');
insert into rules.constants values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'bound', 'NUMBER', '14'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'no', 'BOOLEAN', 'false'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'yes', 'BOOLEAN', 'true'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'label', 'CODE', 'READMIT');
insert into rules.operations values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'gap', 'DAYS'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'within', 'GE'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'same', 'EQ');
insert into rules.arguments values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'gap', 1, 'start'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'gap', 2, 'end'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'within', 1, 'bound'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'within', 2, 'gap'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'same', 1, 'hospital_a'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'same', 2, 'hospital_b');
insert into rules.decision_tables values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'merge', 'FIRST');
insert into rules.decision_rows values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'merge', 10, 'same', 'within'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'merge', 20, 'yes', 'no');
insert into rules.outputs values
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'PAYABLE', 'merge'),
('482b9cdc-9e25-51e6-91f9-cb1f487f4347', 'ROUTING_REASON', 'label');
