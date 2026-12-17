-- Each channel is a single demonstration outlet per city. Prices include sample GST.
-- Only the order endpoint can create these deliveries. They must never appear in
-- the appointment catalog or allow booking at the nominal foreign-key price.
INSERT INTO categories (id,name,icon) VALUES ('shop','Shopping','bag'),('food','Food','meal');
INSERT INTO services (id,category_id,name,description,duration_minutes) VALUES
 ('shop-delivery','shop','Shopping delivery','ONECARE Studio · pilot',60),
 ('food-delivery','food','Food delivery','ONECARE Kitchen · pilot',45);
INSERT INTO city_services (city_id,service_id,price_paise,gst_bps,active)
 SELECT c.id,t.id,1,t.gst,false FROM cities c CROSS JOIN
 (VALUES ('shop-delivery',1800),('food-delivery',500)) t(id,gst)
 WHERE c.id IN ('hyderabad','bengaluru','pune');

CREATE TABLE market_items (
  id text PRIMARY KEY, channel text NOT NULL CHECK (channel IN ('shop','food')),
  name text NOT NULL, department text NOT NULL, description text NOT NULL,
  photo integer NOT NULL CHECK (photo>=0), vegetarian boolean,
  active boolean NOT NULL DEFAULT true
);
CREATE TABLE market_stock (
  city_id text REFERENCES cities, product_id text REFERENCES market_items, variant text NOT NULL,
  unit_paise integer NOT NULL CHECK (unit_paise BETWEEN 1 AND 10000000),
  available integer NOT NULL CHECK (available>=0),
  PRIMARY KEY(city_id,product_id,variant)
);
CREATE TABLE order_lines (
  booking_id uuid REFERENCES bookings, product_id text REFERENCES market_items,
  variant text NOT NULL, name text NOT NULL, quantity integer NOT NULL CHECK (quantity BETWEEN 1 AND 10),
  unit_paise integer NOT NULL CHECK (unit_paise>0),
  PRIMARY KEY(booking_id,product_id,variant)
);
INSERT INTO market_items(id,channel,name,department,description,photo,vegetarian) VALUES
  ('kurta','shop','Teal floral kurta','Women','Soft cotton • straight fit',0,NULL),
  ('shirt','shop','Sage linen shirt','Men','Linen blend • relaxed fit',1,NULL),
  ('shoes','shop','Stride low-tops','Footwear','White sneakers • UK sizes',2,NULL),
  ('bag','shop','Tan crossbody bag','Accessories','Structured shape • adjustable strap',3,NULL),
  ('watch','shop','Classic dial watch','Accessories','Analogue • brown strap',4,NULL),
  ('jhumka','shop','Gold-tone jhumkas','Accessories','Drop earrings • one pair',5,NULL),
  ('backpack','shop','City backpack','Accessories','Teal • padded laptop sleeve',6,NULL),
  ('sari','shop','Plum border sari','Women','Woven gold-tone border',7,NULL),
  ('shades','shop','Square sunglasses','Accessories','Black frame • dark lenses',8,NULL),
  ('biryani','food','Chicken dum biryani','Meals','Basmati rice, mint and spiced chicken',0,false),
  ('paneer','food','Paneer butter masala','Meals','Creamy tomato gravy with naan',1,true),
  ('dosa','food','Masala dosa','South Indian','Potato filling, sambar and chutney',2,true),
  ('pizza','food','Margherita pizza','Fast food','Mozzarella, basil and tomato',3,true),
  ('burger','food','Crispy veg burger','Fast food','Vegetable patty, lettuce and tomato',4,true),
  ('noodles','food','Veg Hakka noodles','Meals','Wok-tossed noodles with peppers',5,true),
  ('idli','food','Idli and chutney','South Indian','Steamed rice cakes with sambar',6,true),
  ('brownie','food','Sundae brownie','Desserts','Chocolate brownie with vanilla ice cream',7,false),
  ('lassi','food','Mango lassi','Drinks','Yoghurt, mango and pistachios',8,true);

INSERT INTO market_stock(city_id,product_id,variant,unit_paise,available)
SELECT c.id,p.product_id,p.variant,p.price,20
FROM cities c CROSS JOIN (VALUES
  ('kurta','S',89900),
  ('kurta','M',89900),
  ('kurta','L',89900),
  ('kurta','XL',89900),
  ('shirt','S',109900),
  ('shirt','M',109900),
  ('shirt','L',109900),
  ('shirt','XL',109900),
  ('shoes','UK 6',149900),
  ('shoes','UK 7',149900),
  ('shoes','UK 8',149900),
  ('shoes','UK 9',149900),
  ('shoes','UK 10',149900),
  ('bag','One size',129900),
  ('watch','One size',169900),
  ('jhumka','One size',39900),
  ('backpack','20 L',119900),
  ('sari','5.5 m',189900),
  ('shades','One size',64900),
  ('biryani','Regular',28900),
  ('paneer','Regular',24900),
  ('dosa','1 piece',11900),
  ('pizza','8 inch',26900),
  ('burger','1 piece',14900),
  ('noodles','Regular',17900),
  ('idli','3 pieces',8900),
  ('brownie','1 serving',15900),
  ('lassi','300 ml',10900)
) p(product_id,variant,price)
WHERE c.id IN ('hyderabad','bengaluru','pune');
