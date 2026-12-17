import { BadRequestException, ConflictException } from '@nestjs/common';
import type { Pool } from 'pg';
import { z } from 'zod';
import { logStatus, visibleBooking } from './bookings';
import { coordinates } from './coverage';
import { transaction } from './database';
import { Actor, city, id, sha256, validate } from './security';

const channel = z.enum(['shop','food']);
const purchase = z.strictObject({
  cityId: city, channel, pin: z.string().regex(/^[1-9]\d{5}$/),
  address: z.string().trim().min(8).max(240), location: coordinates,
  idempotencyKey: id, expectedTotal: z.number().int().positive(),
  lines: z.array(z.strictObject({
    product: city, variant: z.string().min(1).max(48), quantity: z.number().int().min(1).max(10),
  })).min(1).max(20),
});

export async function market(db: Pool, cityId: string, kind: string) {
  const { rows } = await db.query(
    `SELECT i.id,i.channel,i.name,i.department,i.description,i.photo,i.vegetarian,
       json_agg(json_build_object('variant',s.variant,'price',s.unit_paise,'available',s.available)
          ORDER BY array_position(ARRAY['S','M','L','XL'],s.variant),s.variant) AS options
     FROM market_items i JOIN market_stock s ON s.product_id=i.id
     JOIN cities c ON c.id=s.city_id
     WHERE s.city_id=$1 AND i.channel=$2 AND i.active AND c.active
     GROUP BY i.id ORDER BY i.photo`, [validate(city,cityId),validate(channel,kind)]);
  return rows;
}

export async function order(pool: Pool, actor: Actor, body: unknown) {
  const input = validate(purchase, body);
  const digest = sha256('order:' + JSON.stringify(input));
  const sorted = [...input.lines].sort((a,b) =>
    a.product.localeCompare(b.product) || a.variant.localeCompare(b.variant));
  if (sorted.some((v,i) => i && v.product === sorted[i-1].product && v.variant === sorted[i-1].variant)) {
    throw new BadRequestException('Combine duplicate item quantities');
  }
  return transaction(pool, async db => {
    await db.query('SELECT id FROM users WHERE id=$1 FOR UPDATE', [actor.id]);
    const { rows:[prior] } = await db.query(
      'SELECT id,request_hash FROM bookings WHERE customer_id=$1 AND idempotency_key=$2',
      [actor.id,input.idempotencyKey]);
    if (prior) {
      if (prior.request_hash !== digest) throw new ConflictException('Order key already used');
      return visibleBooking(db,actor,prior.id);
    }
    const service = input.channel + '-delivery';
    const { rows:[area] } = await db.query(
      `SELECT o.gst_bps,o.pickup_name,o.pickup_latitude,o.pickup_longitude FROM cities c JOIN city_pins p ON p.city_id=c.id
       JOIN city_services o ON o.city_id=c.id AND o.service_id=$3
       WHERE c.active AND c.id=$1 AND p.pin=$2
       AND o.pickup_name IS NOT NULL
       AND distance_km(c.center_lat,c.center_lng,$4,$5)<=least(25,c.radius_km)
       AND distance_km(c.center_lat,c.center_lng,o.pickup_latitude,o.pickup_longitude)<=least(25,c.radius_km)
       AND distance_km(o.pickup_latitude,o.pickup_longitude,$4,$5)<=25`,
      [input.cityId,input.pin,service,input.location.latitude,input.location.longitude]);
    if (!area) throw new BadRequestException('Delivery unavailable at this address');
    // Acquire stock in stable order and roll back every reservation on any failed line.
    let total = 0;
    const lines = [];
    for (const line of sorted) {
      const { rows:[reserved] } = await db.query(
        `UPDATE market_stock s SET available=s.available-$5
         FROM market_items i WHERE i.active AND i.id=s.product_id AND i.channel=$1
           AND s.city_id=$2 AND s.product_id=$3 AND s.variant=$4 AND s.available >= $5
         RETURNING i.name,s.unit_paise`,
        [input.channel,input.cityId,line.product,line.variant,line.quantity]);
      if (!reserved) throw new ConflictException('Item unavailable. Refresh your basket.');
      total += reserved.unit_paise * line.quantity;
      lines.push({...line, ...reserved});
    }
    if (total !== input.expectedTotal) throw new ConflictException('Prices changed. Review the basket.');
    const net = Math.round(total * 10000 / (10000 + area.gst_bps));
    const { rows:[booking] } = await db.query(
      `INSERT INTO bookings(customer_id,city_id,service_id,scheduled_at,address,pin,
        net_paise,tax_paise,gst_bps,idempotency_key,request_hash,latitude,longitude,
        pickup_name,pickup_latitude,pickup_longitude)
       VALUES ($1,$2,$3,now(),$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15) RETURNING *`,
      [actor.id,input.cityId,service,input.address,input.pin,net,total-net,area.gst_bps,
        input.idempotencyKey,digest,input.location.latitude,input.location.longitude,
        area.pickup_name,area.pickup_latitude,area.pickup_longitude]);
    for (const l of lines) {
      await db.query('INSERT INTO order_lines(booking_id,product_id,variant,name,quantity,unit_paise) VALUES ($1,$2,$3,$4,$5,$6)',
        [booking.id,l.product,l.variant,l.name,l.quantity,l.unit_paise]);
    }
    await logStatus(db,actor,booking);
    return visibleBooking(db,actor,booking.id);
  });
}
