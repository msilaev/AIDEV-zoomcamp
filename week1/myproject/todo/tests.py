# Create your tests here.
from django.test import TestCase
from django.urls import reverse
from .models import Todo
import datetime

class TodoTests(TestCase):
    def test_create_todo(self):
        resp = self.client.post(reverse('todo:create'), {
            "title": "test",
            "description": "desc",
            "due_date": "2030-01-01T12:00",
            "resolved": False
        })
        self.assertEqual(resp.status_code, 302)
        self.assertEqual(Todo.objects.count(), 1)
        t = Todo.objects.first()
        self.assertEqual(t.title, "test")

    def test_toggle_resolved(self):
        t = Todo.objects.create(title="x")
        resp = self.client.get(reverse('todo:toggle', args=[t.pk]))
        t.refresh_from_db()
        self.assertTrue(t.resolved)
