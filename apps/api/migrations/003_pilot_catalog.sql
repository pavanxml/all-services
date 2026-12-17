INSERT INTO cities VALUES ('hyderabad','Hyderabad','36',true),('bengaluru','Bengaluru','29',true),('pune','Pune','27',true);
INSERT INTO city_pins VALUES
  ('hyderabad','500032'),('hyderabad','500081'),('hyderabad','500084'),
  ('bengaluru','560001'),('bengaluru','560038'),('bengaluru','560066'),
  ('pune','411001'),('pune','411014'),('pune','411057');
INSERT INTO categories VALUES
  ('repairs','Appliance repair','ac'),('electrical','Electrical','bolt'),('plumbing','Plumbing','water'),
  ('cleaning','Cleaning','sparkles'),('carpentry','Carpentry','tools'),('pest','Pest control','bug'),
  ('painting','Painting','paint'),('moving','Moving help','truck'),('laundry','Laundry','laundry'),
  ('auto','Vehicle care','car'),('garden','Garden care','leaf'),('tech','Tech support','wifi'),
  ('workplace','Workplace care','office'),('water','Water purifier','drop'),('care','Home assistance','care');
INSERT INTO services VALUES
  ('ac-service','repairs','AC service','Diagnostic check and routine split AC cleaning.',60),
  ('washer-check','repairs','Washing machine check','On-site diagnosis of an appliance fault.',45),
  ('switch-repair','electrical','Switch and socket repair','Inspection and replacement labour for switches and sockets.',45),
  ('fan-install','electrical','Ceiling fan installation','Labour for fitting a customer-provided fan.',45),
  ('leak-repair','plumbing','Tap and leak repair','Check and repair a tap, fixture or visible leak.',45),
  ('drain-check','plumbing','Drain inspection','Assess a blocked household drain.',45),
  ('home-clean','cleaning','Home deep cleaning','Deep cleaning for a compact home.',180),
  ('bathroom-clean','cleaning','Bathroom cleaning','Descaling and fixture cleaning for one bathroom.',60),
  ('furniture-fix','carpentry','Furniture repair visit','On-site assessment and minor furniture repairs.',60),
  ('pest-inspection','pest','Pest inspection','Home visit to assess pest activity and treatment needs.',45),
  ('paint-consult','painting','Painting assessment','Site measurement and a discussion of surfaces and colours.',60),
  ('packing-help','moving','Packing assistance','One person for two hours of packing assistance.',120),
  ('laundry-pickup','laundry','Laundry pickup','Pickup and standard wash for up to three kilograms.',30),
  ('car-wash','auto','Car exterior wash','Basic exterior hand wash at your location.',45),
  ('balcony-garden','garden','Balcony garden care','Pruning, repotting advice and plant maintenance.',60),
  ('wifi-setup','tech','Wi-Fi setup','Install and configure an existing home router.',60),
  ('office-clean','workplace','Office cleaning','Common-area cleaning for a small office.',120),
  ('purifier-check','water','Water purifier check','Inspect an existing home water purifier.',45),
  ('errand-help','care','Household errand assistance','Non-medical help with routine household errands.',60);
INSERT INTO city_services (city_id,service_id,price_paise,gst_bps)
SELECT c.id,p.service_id,p.paise,1800 FROM cities c CROSS JOIN (VALUES
  ('ac-service',59900),('washer-check',39900),('switch-repair',24900),('fan-install',34900),
  ('leak-repair',29900),('drain-check',34900),('home-clean',169900),('bathroom-clean',49900),
  ('furniture-fix',44900),('pest-inspection',39900),('paint-consult',49900),('packing-help',89900),
  ('laundry-pickup',24900),('car-wash',29900),('balcony-garden',59900),('wifi-setup',44900),
  ('office-clean',149900),('purifier-check',39900),('errand-help',49900)
) p(service_id,paise);
INSERT INTO subscription_plans VALUES ('home-care','ONECARE Home','Explore a 30-day pilot membership. Online renewal is unavailable.',29900,true);
